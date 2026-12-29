import 'dart:async';

import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/group/crew_tracker.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_receive_position.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_stop_receive_position.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_subscribed.dart';
import 'package:hollybike/shared/websocket/websocket_client.dart';
import 'package:hollybike/shared/websocket/websocket_message.dart';

/// The first roster refresh must be tied to the same account as the guide,
/// including after an activity recreation or a foreground account switch.
class _Group extends RideGroupApi {
  final SessionKey owner;
  _Group(super.client, super.eventId, this.owner);

  @override
  Future<RideGroup> request([Map<String, dynamic>? change]) async {
    if ((await client.authPersistence?.currentSession)?.key != owner) {
      throw GroupSessionChanged();
    }
    final roster = await super.request(change);
    if (session != owner ||
        (await client.authPersistence?.currentSession)?.key != owner) {
      throw GroupSessionChanged();
    }
    return roster;
  }
}

/// A receive-only subscription for a restored live event. Never use a phone
/// profile repository (which would load names and avatars) or send own fixes.
class AutoCrew extends CrewWatch {
  final SessionKey _owner;
  final WebsocketClient Function(AuthSession)? _create;
  AutoCrew._(
    DioClient client,
    this._owner,
    int event,
    int self,
    CrewStage? stage,
    this._create,
  ) : super(
        _Group(client, event, _owner),
        self,
        () => null,
        restoredStage: stage,
      );

  /// A link to road conditions may bypass the event screen entirely.
  /// Only join a current, participating leg, never a future proposed stage.
  static AutoCrew? variant(
    DioClient client,
    SessionKey owner,
    EventDetails event,
    int? step,
  ) {
    final stage = RideStage.current(event);
    if (client.authPersistence == null ||
        event.event.id <= 0 ||
        stage == null ||
        stage.stepId != step ||
        stage.riderId <= 0) {
      return null;
    }
    return AutoCrew._(client, owner, event.event.id, stage.riderId, null, null);
  }

  static AutoCrew? restore(
    DioClient client,
    SessionKey owner,
    Map data,
    GuideRoute route, {
    WebsocketClient Function(AuthSession)? create,
  }) {
    final event = data['event'], self = data['crewSelf'];
    if (data['network'] != true ||
        data['simulation'] == true ||
        data['crewEnabled'] != true ||
        data['account'] != accountFolder(owner) ||
        client.authPersistence == null ||
        event is! int ||
        event <= 0 ||
        self is! int ||
        self <= 0) {
      return null;
    }
    // Private connectors and personal variants cannot define group deviations.
    final stage = data['regrouping'] == true || data['variant'] == true
        ? null
        : CrewStage(route, {
            for (final stop in route.checkpoints)
              if (stop.pause > 0) stop.at: stop.label,
          }, 'Arrivée');
    return AutoCrew._(client, owner, event, self, stage, create);
  }

  WebsocketClient? _socket;
  StreamSubscription<WebsocketMessage>? _messages;
  Timer? _retry, _timeout;
  bool _closed = false;
  int _revision = 0, _seconds = 3;

  @override
  void update(RideGroup group) {
    super.update(group);
    if (!_closed &&
        guiding &&
        available &&
        _timeout == null &&
        _retry == null) {
      unawaited(_open());
    }
  }

  Future<void> _open() async {
    final token = ++_revision;
    bool valid() => !_closed && guiding && token == _revision && available;
    void lost() {
      if (_revision != token || _closed) return;
      _disconnect();
      if (!guiding || !available) return;
      _retry = Timer(Duration(seconds: _seconds), () {
        _retry = null;
        if (!_closed && guiding && available) unawaited(_open());
      });
      _seconds = (_seconds * 2).clamp(3, 60);
    }

    _timeout = Timer(const Duration(seconds: 15), lost);
    try {
      final auth = api.client.authPersistence!;
      final account = await auth.currentSession;
      if (!valid()) return;
      if (account == null || account.key != _owner) {
        invalidate();
        return;
      }
      final socket = _socket =
          _create?.call(account) ??
          WebsocketClient(session: account, authPersistence: auth);
      await socket.connect();
      if (!valid()) {
        socket.close();
        return;
      }
      socket.pingInterval(15);
      final channel = 'event/${api.eventId}';
      _messages = socket.stream.listen(
        (message) {
          if (!valid() || message.channel != channel) return;
          switch (message.data) {
            case WebsocketSubscribed status:
              if (!status.subscribed) return invalidate();
              _timeout?.cancel();
              _seconds = 3;
              connection(true);
            case WebsocketReceivePosition position:
              receive(position);
            case WebsocketStopReceivePosition removed:
              withdraw(removed.userId);
            default:
              lost();
          }
        },
        onError: (Object _) => lost(),
        onDone: lost,
      );
      await socket.subscribe(channel);
    } catch (_) {
      lost();
    }
  }

  void _disconnect() {
    _revision++;
    _retry?.cancel();
    _retry = null;
    _timeout?.cancel();
    _timeout = null;
    unawaited(_messages?.cancel());
    _messages = null;
    _socket?.close();
    _socket = null;
    if (!_closed) connection(false);
  }

  @override
  void invalidate() {
    super.invalidate();
    _disconnect();
  }

  @override
  void guidance(bool value) {
    super.guidance(value);
    if (!value) _disconnect();
  }

  @override
  void dispose() {
    _closed = true;
    _disconnect();
    super.dispose();
  }
}

/// Share the phone's stationarity rule. Neither alerts nor a low speed from
/// one GPS sample allow sending. A confirmed signal contains no coordinates.
class AutoSignal {
  final _stop = StopCheck();
  GuideFix? _last;
  bool _sending = false;

  void accept(GuideSession session, int now) {
    final fix = session.fix;
    if (fix == null || session.uncertainGps || session.moving) {
      _stop.reset();
      _last = null;
      return;
    }
    _stop.accept(
      now: now,
      time: fix.time,
      speed: fix.speed,
      accuracy: fix.accuracy,
      distance: _last?.point.distance(fix.point) ?? 0,
    );
    _last = fix;
  }

  bool stopped(GuideSession session, int now) =>
      session.fresh(now) &&
      !session.moving &&
      !session.uncertainGps &&
      _stop.stopped(now) &&
      _last == session.fix;

  Future<String> send(
    CrewWatch? crew,
    String command,
    GuideSession session,
    int now,
  ) async {
    final value = command.replaceFirst('autoSignal:', '');
    if (crew == null ||
        !crew.guiding ||
        !crew.available ||
        session.arrived ||
        !command.startsWith('autoSignal:') ||
        (value != 'clear' && !rideSignals.containsKey(value))) {
      return 'Groupe indisponible';
    }
    if (!stopped(session, now)) {
      return 'Arrêtez-vous avant de prévenir le groupe';
    }
    if (_sending) return 'Envoi en cours';
    _sending = true;
    try {
      final updated = await crew.api.request({
        'action': 'signal',
        'value': value,
      });
      crew.update(updated);
      if (!updated.live ||
          updated.self != crew.self ||
          updated.byId(crew.self) == null) {
        return 'Groupe indisponible';
      }
      return value == 'clear' ? 'Signal retiré' : 'Groupe prévenu';
    } on GroupSessionChanged {
      crew.invalidate();
      return 'Groupe indisponible';
    } catch (_) {
      return 'Impossible de prévenir le groupe';
    } finally {
      _sending = false;
    }
  }
}
