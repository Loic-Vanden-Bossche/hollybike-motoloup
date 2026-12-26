import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/radar_service.dart';

/// The time on the map is only committed once its tiles have arrived. Slow
/// connections stretch playback rather than racing the map through timestamps.
class RadarPlayback extends ChangeNotifier {
  RadarPlayback(this.draw);
  final void Function(int time, double opacity, String path) draw;
  RadarTimeline? timeline;
  int? shown, requested;
  bool playing = false, failed = false;
  double opacity = .78;
  int? _queued;
  Timer? _timer;
  bool get loading => shown != requested && !failed;
  int get index => timeline?.times.indexOf(_queued ?? requested ?? -1) ?? -1;

  void update(RadarTimeline next, {bool restart = false}) {
    final old = timeline;
    timeline = next;
    final target = requested;
    if (restart ||
        _queued != null && !next.times.contains(_queued) ||
        old == null ||
        target == null ||
        !next.times.contains(target) ||
        (old.latest == target && next.latest != target) ||
        old.pathFor(target) != next.pathFor(target)) {
      _request(next.latest);
    } else {
      notifyListeners();
    }
  }

  void _request(int time) {
    _timer?.cancel();
    _queued = null;
    requested = time;
    failed = false;
    _timer = Timer(
      const Duration(seconds: 15),
      () => complete(time, ok: false),
    );
    notifyListeners();
    draw(time, opacity, timeline!.pathFor(time));
  }

  void complete(int time, {required bool ok}) {
    if (time != requested || _queued != null) return;
    _timer?.cancel();
    failed = !ok;
    if (!ok) {
      playing = false;
      shown = null;
    } else {
      shown = time;
      if (playing) {
        final next = index + 1;
        if (next >= timeline!.times.length) {
          playing = false;
        } else {
          _timer = Timer(const Duration(milliseconds: 720), () {
            if (!playing) return;
            final frames = timeline!.times;
            final i = frames.indexOf(time);
            if (i < 0 || i + 1 >= frames.length) {
              playing = false;
              notifyListeners();
            } else {
              _request(frames[i + 1]);
            }
          });
        }
      }
    }
    notifyListeners();
  }

  void select(int i, {bool dragging = false}) {
    playing = false;
    _timer?.cancel();
    final time = timeline!.times[i];
    if (dragging) {
      _queued = time;
    } else {
      _request(time);
      return;
    }
    notifyListeners();
  }

  void toggle() {
    if (playing) {
      playing = false;
      if (!loading) _timer?.cancel();
      notifyListeners();
    } else {
      playing = true;
      final frames = timeline!.times;
      _request(frames[(index + 1) % frames.length]);
    }
  }

  void suspend() {
    _timer?.cancel();
    playing = failed = false;
    _queued = requested = shown = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
