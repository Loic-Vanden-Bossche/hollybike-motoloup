import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_notification.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';

/// Only one engine computes turns at a time. While the UI owns the live crew,
/// weather and re-routing tools it checkpoints the active leg in service RAM.
/// On detach the service resumes the same matcher and speech thresholds.
class GuideTransfer {
  GuideRoute? _route;
  Map<String, Object?> save(
    GuideSession session,
    GuideOptions options,
    bool voice,
  ) {
    final changed = _route != session.current;
    _route = session.current;
    return {
      'version': 1,
      'options': options.toJson(),
      'voice': voice,
      'state': session.checkpoint(),
      if (changed)
        'plan': Uint8List.sublistView(
          const StandardMessageCodec().encodeMessage(session.plan())!,
        ),
    };
  }

  static GuideSession restore(Map data) {
    if (data['version'] != 1) throw const FormatException();
    final bytes = data['plan'] as Uint8List;
    // A byte array nested inside a MethodChannel envelope can start at any
    // offset. Rebase it before the codec reads aligned Float64 route points.
    final aligned = bytes.offsetInBytes % 8 == 0
        ? bytes
        : Uint8List.fromList(bytes);
    final plan = const StandardMessageCodec().decodeMessage(
      ByteData.sublistView(aligned),
    );
    return GuideSession.restore(plan as Map, data['state'] as Map);
  }
}

class ServiceGuide {
  final String id;
  final GuideSession session;
  final GuideOptions options;
  final Future<void> Function(String, Map<String, Object>) send;
  final int Function() _now;
  final _announcements = GuideAnnouncements();
  final _frames = GuideNotificationFrames();
  static const _voice = MethodChannel('com.hollybike/guidance');
  bool voice;
  bool _closed = false;
  int _audioGeneration = 0, _retry = 0;
  String? _audioIssue, _issue;
  Timer? _timer, _finish;

  ServiceGuide(this.id, Map data, this.send, {int Function()? clock})
    : session = GuideTransfer.restore(data),
      options = GuideOptions.read(data['options']),
      voice = data['voice'] == true,
      _now = clock ?? (() => DateTime.now().millisecondsSinceEpoch) {
    if (data['announcements'] case final Map saved) {
      _announcements.restore(saved, _now());
    }
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => tick());
    tick();
  }

  void tick() {
    if (_closed) return;
    if (!session.arrived && !session.fresh(_now()) && session.fix != null) {
      if (_issue == null) {
        session.suspend();
        _issue = 'Signal GPS perdu';
        unawaited(_audio('stop'));
      }
    }
    _publish();
  }

  void accept(Position position) {
    if (_closed || session.arrived) return;
    final now = _now();
    if (!session.accept(
      GuideFix(
        Location(position.longitude, position.latitude),
        position.timestamp.millisecondsSinceEpoch,
        position.accuracy,
        position.speed,
        position.heading,
      ),
      now,
    )) {
      return;
    }
    _issue = null;
    final scene = GuideScene.read(session, now);
    if (voice && now >= _retry) {
      final text = _announcements.next(
        session,
        scene,
        now,
        repeatTurn: _retry > 0,
        options: options,
      );
      _retry = 0;
      if (text != null) unawaited(_say(text));
    }
    _publish(scene);
  }

  Future<Object?> _audio(String command, [String? text]) async {
    try {
      return await _voice.invokeMethod<Object>(command, text);
    } catch (_) {
      return false;
    }
  }

  Future<void> _say(String text) async {
    final generation = _audioGeneration;
    final result = await _audio('speak', text);
    if (_closed || generation != _audioGeneration) return;
    if (result == 'busy') {
      _retry = _now() + 5000;
    } else if (result != true) {
      voice = false;
      _audioIssue = 'Sortie audio indisponible';
      _publish();
    }
  }

  Future<void> action(String command) async {
    if (_closed ||
        session.arrived ||
        !const {'voice', 'repeat'}.contains(command)) {
      return;
    }
    final repeat = command == 'repeat';
    if (repeat && !session.fresh(_now())) return;
    final generation = ++_audioGeneration;
    if (!repeat && voice) {
      voice = false;
      _retry = 0;
      _publish();
      await _audio('stop');
      return;
    }
    if (!voice) {
      final ready = await _audio('prepare');
      if (_closed || generation != _audioGeneration) return;
      if (ready != true) {
        _audioIssue = 'Voix française indisponible';
        _publish();
        return;
      }
    }
    _audioIssue = null;
    if (!repeat) voice = true;
    _publish();
    final now = _now();
    final text = repeat
        ? _announcements.repeat(session, now)
        : _announcements.next(
                session,
                GuideScene.read(session, now),
                now,
                repeatTurn: true,
                options: options,
              ) ??
              'Guidage vocal activé';
    if (text != null) await _say(text);
  }

  void _publish([GuideScene? scene]) {
    final now = _now();
    final frame = _frames.next(
      session,
      scene ?? GuideScene.read(session, now),
      now,
      voice: voice,
      discreet: options.discreet,
      issue: _issue,
      audioIssue: _audioIssue,
    );
    if (frame != null) {
      unawaited(send('guideFrame', {'id': id, 'frame': frame}));
    }
    if (session.arrived) {
      _finish ??= Timer(const Duration(seconds: 12), () {
        if (!_closed) unawaited(send('guideFinished', {'id': id}));
      });
    }
  }

  Map<String, Object?> snapshot() => {
    ...GuideTransfer().save(session, options, voice),
    'announcements': _announcements.checkpoint(_now()),
  };

  void dispose() {
    _closed = true;
    _timer?.cancel();
    _finish?.cancel();
  }
}
