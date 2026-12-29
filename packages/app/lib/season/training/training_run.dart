import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hollybike/shared/types/json_map.dart';

String clockLabel(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds ~/ 60) % 60;
  final rest = seconds % 60;
  return '${hours > 0 ? "$hours:" : ""}${minutes.toString().padLeft(2, "0")}:${rest.toString().padLeft(2, "0")}';
}

String meterLabel(num meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(2).replaceFirst('.', ',')} km';

class WorkoutLeg {
  final int block, repeat, count, target;
  final bool timed;
  final String name;
  WorkoutLeg(this.block, this.repeat, JsonMap row)
    : count = row['repeat'] ?? 1,
      target = row['target'],
      timed = row['unit'] == 'seconds',
      name = row['name'];
  String get title => count == 1 ? name : '$name · ${repeat + 1}/$count';
  String label(int n) => timed ? clockLabel(n) : meterLabel(n);
  static List<WorkoutLeg> expand(JsonMap session) => [
    for (final (index, block)
        in (session['blocks'] as List).cast<JsonMap>().indexed)
      for (var i = 0; i < (block['repeat'] ?? 1); i++)
        WorkoutLeg(index, i, block),
  ];
}

class TrainingRun extends ChangeNotifier {
  final List<WorkoutLeg> legs;
  final int start;
  final bool indoor, electric;
  final double load;
  final String? bike;
  TrainingRun(
    JsonMap session, {
    required this.start,
    required this.indoor,
    this.bike,
    this.electric = false,
    this.load = 0,
  }) : legs = WorkoutLeg.expand(session),
       _anchor = start;
  final laps = <JsonMap>[], samples = <JsonMap>[];
  int index = 0, seconds = 0, _atSeconds = 0, _offset = 0, _anchor;
  double _meters = 0, _atMeters = 0;
  int? get meters => _measured ? _meters.round() : null;
  bool _measured = false,
      _legMeasured = false,
      paused = false,
      finished = false,
      declared = false;
  bool navigating = false;
  int _quietUntil = 0;
  bool? _safeCue;
  int _sampleInterval = 1;
  int get recordingFrom => _anchor;
  int _lastSensorAt = 0;
  double? _lastSpeed;
  bool get complete => index == legs.length;
  WorkoutLeg? get leg => legs.elementAtOrNull(index);
  int get covered => seconds - _atSeconds;
  int get remaining => leg == null
      ? 0
      : math.max(
          0,
          leg!.target - (leg!.timed ? covered : (_meters - _atMeters).round()),
        );
  int get completed => laps
      .where((l) => l['state'] == 'done')
      .map((l) => (l['block'], l['repeat']))
      .toSet()
      .length;
  bool get canRepeat => laps.length + legs.length - index < 256;
  String get counter =>
      'Bloc ${math.min(index + 1, legs.length)} sur ${legs.length}';
  String get title => leg?.title ?? 'Séance terminée';
  String get left => leg?.label(remaining) ?? clockLabel(seconds);

  /// Navigation announces its own directions. A quiet period survives a
  /// corner so a late sport notification can't interrupt an ongoing cue.
  void guidance(int now, {required bool quiet}) {
    _safeCue = !quiet;
    if (quiet) _quietUntil = now + 4000;
  }

  bool canPulse(int now) =>
      !navigating || (_safeCue == true && now >= _quietUntil);

  /// Wall-clock offsets include time with the display locked. An explicit
  /// pause or a recovered checkpoint always starts a new timing interval.
  void resume(int now) {
    if (finished) return;
    if (paused && samples.isNotEmpty && samples.length < 7200) {
      // Keep the discontinuity in every curve and in the GPS stream.
      samples.add({'seconds': seconds, 'meters': ?meters});
    }
    _anchor = now;
    _offset = seconds;
    paused = false;
    notifyListeners();
  }

  void pause() {
    if (finished) return;
    _lastSpeed = null;
    paused = true;
    notifyListeners();
  }

  void _lap(String state, int end, double distance) {
    final current = leg!;
    laps.add({
      'block': current.block,
      'repeat': current.repeat,
      'state': state,
      'seconds': end - _atSeconds,
      if (_legMeasured) 'meters': distance.round() - _atMeters.round(),
    });
    _atSeconds = end;
    _atMeters = distance;
    _legMeasured = false;
  }

  void _advance(int end, double distance) {
    // Split a delayed callback at the actual block boundaries. A distance
    // block without observed progress cannot finish on the clock alone.
    double left = seconds.toDouble(), base = _meters;
    while (leg != null) {
      final current = leg!;
      final next = current.timed
          ? _atSeconds + current.target
          : _atMeters + current.target;
      final total = current.timed ? end : distance;
      if (total < next) break;
      final begin = current.timed ? left : base;
      final ratio = total == begin
          ? 1.0
          : ((next - begin) / (total - begin)).clamp(0, 1);
      left = left + (end - left) * ratio;
      base = base + (distance - base) * ratio;
      _lap('done', left.round(), base);
      index++;
      if (complete) {
        finished = true;
        paused = true;
        seconds = _atSeconds;
        _meters = base;
        return;
      }
      _legMeasured = distance > base;
    }
    seconds = end;
    _meters = distance;
  }

  /// Returns true only for a new transition eligible for haptic feedback.
  bool tick(
    int now, {
    double? delta,
    JsonMap metrics = const {},
    JsonMap location = const {},
  }) {
    if (finished || paused) return false;
    final end = (_offset + (now - _anchor) ~/ 1000).clamp(seconds, 604800);
    final old = index;
    if (indoor) {
      // Integrate only contiguous wheel/indoor-trainer observations.
      delta = null;
      final speed = (metrics['speed'] as num?)?.toDouble();
      if (speed != null) {
        final span = now - _lastSensorAt;
        if (_lastSpeed != null && span > 0 && span <= 2500) {
          delta = (speed + _lastSpeed!) * span / 7200;
        }
        _lastSensorAt = now;
        _lastSpeed = speed;
      } else if (end > seconds) {
        _lastSpeed = null;
      }
    }
    if (delta != null && delta.isFinite && delta >= 0) {
      _legMeasured = true;
      _measured = true;
    } else {
      delta = 0;
    }
    _advance(end, (_meters + delta).clamp(0, 5000000));
    if (samples.isEmpty ||
        seconds - (samples.last['seconds'] as int) >= _sampleInterval) {
      if (samples.length >= 7200) {
        final reduced = [
          // Sample long sessions at a coarser scale. Keep a break for
          // individual streams that dropped out at the omitted tick.
          for (var i = 0; i < samples.length; i += 2)
            if (i == 0)
              samples.first
            else
              {
                for (final entry in samples[i].entries)
                  if (samples[i - 1].containsKey(entry.key) ||
                      entry.key == 'meters')
                    entry.key: entry.value,
              },
        ];
        samples
          ..clear()
          ..addAll(reduced);
        _sampleInterval *= 2;
      }
      samples.add({
        'seconds': seconds,
        'meters': ?meters,
        if (!indoor) ...location,
        for (final key in const ['speed', 'heart', 'power', 'cadence'])
          key: ?metrics[key],
      });
    }
    if (seconds == 604800 && !finished) {
      stop();
    } else {
      notifyListeners();
    }
    return old != index && canPulse(now);
  }

  void skip({bool repeat = false}) {
    if (finished || repeat && !canRepeat) return;
    if (!repeat || covered > 0 || _meters > _atMeters) {
      _lap(repeat ? 'partial' : 'skip', seconds, _meters);
    }
    if (!repeat) index++;
    if (complete) {
      finished = true;
      paused = true;
    }
    notifyListeners();
  }

  void declareBlock() {
    if (finished || !indoor || leg!.timed) return;
    if (_atMeters + leg!.target > 5000000) return;
    _meters = _atMeters + leg!.target;
    _measured = _legMeasured = declared = true;
    _lap('done', seconds, _meters);
    index++;
    if (complete) {
      finished = true;
      paused = true;
    }
    notifyListeners();
  }

  void declareTotal(int total) {
    if (!finished ||
        !indoor ||
        _measured && !declared ||
        total < 0 ||
        total > 5000000) {
      return;
    }
    _meters = total.toDouble();
    _measured = declared = true;
    notifyListeners();
  }

  void stop() {
    if (finished) return;
    _lap('partial', seconds, _meters);
    finished = paused = true;
    notifyListeners();
  }

  JsonMap get result => {
    'start': start,
    'seconds': seconds,
    'meters': ?meters,
    'bike': ?bike,
    'indoor': indoor,
    'electric': electric,
    'load': load,
    'declared': declared,
    'laps': laps,
    'samples': samples,
  };

  JsonMap checkpoint(JsonMap session) => {
    ...result,
    'steps': session['blocks'],
    'activity': session['activity'],
    'index': index,
    'atSeconds': _atSeconds,
    'atMeters': _atMeters,
    'exactMeters': _meters,
    'legMeasured': _legMeasured,
    'finished': finished,
    'interval': _sampleInterval,
  };

  factory TrainingRun.restore(JsonMap session, JsonMap data) {
    List<Object> steps(List blocks) => [
      for (final row in blocks)
        (row['name'], row['unit'], row['target'], row['repeat'] ?? 1),
    ];
    if (session['activity'] != data['activity'] ||
        !listEquals(steps(session['blocks']), steps(data['steps']))) {
      throw const FormatException('Les blocs de la séance ont changé.');
    }
    final run =
        TrainingRun(
            session,
            start: data['start'],
            indoor: data['indoor'],
            bike: data['bike'],
            electric: data['electric'],
            load: data['load'],
          )
          ..paused = true
          ..finished = data['finished']
          ..index = data['index']
          ..seconds = data['seconds']
          .._meters = data['exactMeters']
          .._atSeconds = data['atSeconds']
          .._atMeters = data['atMeters']
          .._measured = data['meters'] != null
          .._legMeasured = data['legMeasured']
          ..declared = data['declared']
          .._sampleInterval = data['interval'];
    run.laps.addAll((data['laps'] as List).cast<JsonMap>());
    run.samples.addAll((data['samples'] as List).cast<JsonMap>());
    return run;
  }
}
