import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';

// Shared with the freshness window in assets/ride_map/live_metrics.js.
const sharedPositionLifetimeMs = 60000;

const ridePaces = {
  'main': 'Groupe principal',
  'easy': 'Tranquille',
  'steady': 'Régulier',
  'brisk': 'Dynamique',
};

const rideDuties = {
  'rider': 'Pilote',
  'lead': 'Ouvreur',
  'sweep': 'Serre-file',
};

const rideSignals = {
  'ok': 'Tout va bien',
  'pause': 'Je fais une pause',
  'fuel': 'Besoin d’essence',
  'mechanical': 'Problème mécanique',
  'meet': 'Je vous rejoins au prochain arrêt',
};

class RideMember {
  final int id;
  final String name;
  final bool organizer;
  final String pace;
  final String duty;
  final int? pilot, branch;
  final String? branchDuty;
  final String attendance;
  final int? arrival;
  final String? signal;
  final int? reported;

  RideMember.fromJson(Map<String, dynamic> json)
    : id = json['id'],
      name = json['name'],
      organizer = json['organizer'],
      pace = json['pace'],
      duty = json['duty'],
      pilot = json['pilot'],
      branch = json['branch'],
      branchDuty = json['branchDuty'],
      attendance = json['attendance'],
      arrival = json['arrival'],
      signal = json['signal'],
      reported = json['reported'];

  // Branches can use identical pace labels. Legacy rides still group by pace.
  (int?, String?) get ridingGroup => (branch, branch == null ? pace : null);
  String get ridingDuty => branchDuty ?? duty;
  bool get needsHelp => signal == 'fuel' || signal == 'mechanical';
  bool get late => attendance == 'late';
  bool get checkedIn => attendance == 'here';
  String get role => pilot == null ? rideDuties[duty]! : 'Passager';
}

class RideGroup {
  final int self;
  final String phase;
  final int start;
  final int? finish;
  final int now;
  final List<RideMember> members;

  RideGroup.fromJson(Map<String, dynamic> json)
    : self = json['self'],
      phase = json['phase'],
      start = json['start'],
      finish = json['finish'],
      now = json['now'],
      members = (json['members'] as List)
          .map((m) => RideMember.fromJson(m))
          .toList();

  bool get live => phase == 'Now';
  bool get draft => phase == 'Pending';
  late final _users = {for (final m in members) m.id: m};
  late final _passengers = {
    for (final m in members)
      if (m.pilot != null) m.pilot!: m,
  };
  RideMember get me => _users[self]!;
  RideMember? passenger(int id) => _passengers[id];
  RideMember? byId(int? id) => _users[id];
  RideMember? holder(String pace, String duty) => duty == 'rider'
      ? null
      : members.where((m) => m.pace == pace && m.duty == duty).firstOrNull;

  List<RideMember> pilotsFor(int id) => members
      .where(
        (m) =>
            m.id != id && m.pilot == null && (passenger(m.id)?.id ?? id) == id,
      )
      .toList();

  List<RideMember> forPace(String key) {
    final list = members.where((m) => m.pace == key).toList();
    int order(RideMember m) => switch (m.duty) {
      'lead' => 0,
      'sweep' => 2,
      _ => 1,
    };
    list.sort((a, b) {
      if (a.id == b.id) return 0;
      final first = byId(a.pilot) ?? a, second = byId(b.pilot) ?? b;
      final duty = order(first).compareTo(order(second));
      if (duty != 0) return duty;
      final name = first.name.toLowerCase().compareTo(
        second.name.toLowerCase(),
      );
      if (name != 0) return name;
      if (first.id != second.id) return first.id.compareTo(second.id);
      return a.pilot == null ? -1 : 1;
    });
    return list;
  }
}

class GroupSessionChanged implements Exception {}

class RideGroupApi {
  final DioClient client;
  SessionKey? _session;
  SessionKey? get session => _session;
  final int eventId;
  final CancelToken _cancel = CancelToken();
  RideGroupApi(this.client, this.eventId);

  Future<RideGroup> request([Map<String, dynamic>? change]) async {
    // Never submit an open sheet under a newly selected account.
    final auth = client.authPersistence;
    if (auth != null) {
      final current = (await auth.currentSession)?.key;
      if (current == null || (_session != null && current != _session)) {
        throw GroupSessionChanged();
      }
      _session = current;
    }
    final result = await client.dio.request<Map<String, dynamic>>(
      '/events/$eventId/group',
      data: change,
      options: Options(
        method: change == null ? 'GET' : 'PATCH',
        extra: {if (_session != null) AuthInterceptor.sessionKey: _session},
        receiveTimeout: const Duration(seconds: 12),
      ),
      cancelToken: _cancel,
    );
    return RideGroup.fromJson(result.data!);
  }

  void close() => _cancel.cancel();
}

/// A recent series of stationary fixes is required to send a live message.
/// A missing speed, a stale fix or a large jump can never unlock sending.
class StopCheck {
  final double threshold;
  StopCheck({this.threshold = 1});
  int? _since;
  int? _last;
  bool moving = false;

  void reset() {
    _since = null;
    _last = null;
    moving = false;
  }

  void accept({
    required int now,
    required int time,
    required double speed,
    required double accuracy,
    required double distance,
  }) {
    if (time > now + 2000 ||
        now - time > 6000 ||
        !accuracy.isFinite ||
        accuracy < 0 ||
        accuracy > 50 ||
        !speed.isFinite ||
        speed < 0 ||
        !distance.isFinite) {
      reset();
      return;
    }
    if (_last != null && time <= _last!) return;
    if (_last == null || time - _last! > 6000) _since = null;
    _last = time;
    moving = speed >= threshold || distance > 12;
    if (moving) {
      _since = null;
    } else {
      _since ??= time;
    }
  }

  bool stopped(int now) =>
      _since != null &&
      _last != null &&
      _last! - _since! >= 3000 &&
      now - _last! <= 6000 &&
      now >= _last! - 2000;
}
