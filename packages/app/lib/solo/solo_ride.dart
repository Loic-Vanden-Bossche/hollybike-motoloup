import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/offline/recording.dart';

import 'solo_plan.dart';

/// Published club routes contain coordinates only. Personal photos, dates,
/// speed, bike, device and membership never belong to that payload.
class SoloRide {
  final Directory dir;
  final int id, owner;
  String name;
  final SoloMode mode;
  int? bike;
  int meters, seconds, ascent;
  Recording? _log;
  SoloPlan? _plan;
  String? _destination;
  final List<File> photos;
  final List<int> breaks;
  final _path = <Point>[];
  int _processed = 0;
  double _length = 0;
  int _duration = 0;
  double? _altitude;

  SoloRide._(
    this.dir,
    this.id,
    this.owner,
    this.name,
    this.mode,
    this.bike,
    this.meters,
    this.seconds,
    this.ascent,
    this.photos,
    this.breaks,
    this._log,
    this._plan,
  );

  // The personal directory is already scoped by server and owner. A rename,
  // photo or bike assignment does not change the recorded route.
  late final String previewIdentity = PreviewCache.identity([
    'solo',
    dir.path,
    owner,
    id,
    meters,
    seconds,
    ascent,
  ]);

  DateTime get date => DateTime.fromMicrosecondsSinceEpoch(id);
  bool get saved => _log == null;
  Recording? get journal => _log;
  SoloPlan? get plan => _plan;
  List<Point> get path => _path;

  /// Only the current section can lead up to the bike on the Ride map.
  /// Journal accuracy is stored in decimetres. Reject the same outliers as
  /// the live GPS indicator without changing the saved ride.
  List<Point> get recentTrail {
    final samples = _log?.fixes;
    if (samples == null) return const [];
    final start = math.max(breaks.lastOrNull ?? 0, _path.length - 256);
    var i = _path.length;
    while (i > start && samples[i - 1][4] <= 650) {
      i--;
    }
    return _path.sublist(i);
  }

  int get count => _log?.fixes.length ?? _path.length;
  int? get lastFix => _log?.fixes.lastOrNull?.first;
  double? get speed {
    final last = _log?.fixes.lastOrNull;
    return last == null || last[5] < 0 ? null : last[5] * .036;
  }

  File get _summary => File('${dir.path}/ride.json');
  File get _track => File('${dir.path}/track.open');

  static Future<SoloRide> begin(
    Directory root,
    int owner,
    int? bike,
    SoloPlan plan,
    String name,
  ) async {
    final id = DateTime.now().microsecondsSinceEpoch;
    final dir = await Directory('${root.path}/solo-$id').create();
    final log = await Recording.personal(dir, name);
    final ride = SoloRide._(
      dir,
      id,
      owner,
      name,
      plan.mode,
      bike,
      0,
      0,
      0,
      [],
      [],
      log,
      plan,
    );
    await File('${dir.path}/plan.json')
        .writeAsString(jsonEncode(plan), flush: true);
    await ride._save(false);
    return ride;
  }

  static Future<SoloRide> read(Directory dir, {bool repair = true}) async {
    final json = jsonDecode(await File('${dir.path}/ride.json').readAsString());
    final photos =
        await dir
              .list(followLinks: false)
              .where(
                (f) =>
                    f is File &&
                    RegExp(r'^photo-\d+\.jpg$')
                        .hasMatch(f.uri.pathSegments.last),
              )
              .cast<File>()
              .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final saved = json['saved'] == true;
    final ride = SoloRide._(
      dir,
      json['id'],
      json['owner'],
      json['name'],
      SoloMode.values.byName(json['mode']),
      json['bike'],
      json['meters'],
      json['seconds'],
      json['ascent'],
      photos,
      (json['breaks'] as List).cast<int>(),
      null,
      null,
    );
    ride._destination = json['destination'];
    if (!saved) {
      ride._plan = SoloPlan.read(
        jsonDecode(await File('${dir.path}/plan.json').readAsString()),
      );
      ride._log = await Recording.read(ride._track, repair: repair);
      ride.ascent = 0;
      ride.update();
    }
    return ride;
  }

  Future<void> _save(bool saved) async {
    final temp = File('${_summary.path}.new');
    await temp.writeAsString(
      jsonEncode({
        'id': id,
        'owner': owner,
        'name': name,
        'mode': mode.name,
        'destination': _destination,
        'bike': bike,
        'meters': meters,
        'seconds': seconds,
        'ascent': ascent,
        'saved': saved,
        'breaks': breaks,
      }),
      flush: true,
    );
    await temp.rename(_summary.path);
  }

  Future<void> markResume() async {
    if (count == 0 || breaks.lastOrNull == count) return;
    breaks.add(count);
    await _save(false);
  }

  // Incremental statistics. Never count the gap while the GPS was paused.
  void update() {
    final samples = _log?.fixes;
    if (samples == null) return;
    while (_processed < samples.length) {
      final i = _processed++;
      final fix = samples[i];
      final point = [fix[1] / 1e5, fix[2] / 1e5];
      final alt = fix[3] / 10;
      final elapsed = i == 0 ? 0 : fix[0] - samples[i - 1][0];
      final distance = i == 0 ? 0.0 : metersBetween(_path.last, point);
      if ((elapsed > 120000 || distance >= elapsed * .1 && distance > 100) &&
          !breaks.contains(i)) {
        breaks.add(i);
      }
      if (i == 0 || breaks.contains(i)) {
        _altitude = alt;
      } else {
        _duration += elapsed;
        if (distance > 2 &&
            distance < elapsed * .1 &&
            (fix[5] < 0 || fix[5] > 45)) {
          _length += distance;
          final gain = alt - _altitude!;
          if (gain.abs() >= 5) {
            if (gain > 0) ascent += gain.round();
            _altitude = alt;
          }
        }
      }
      _path.add(point);
    }
    meters = _length.round();
    seconds = _duration ~/ 1000;
  }

  Future<List<Point>> trace() async {
    if (_path.isNotEmpty) return _path;
    final log = await Recording.read(_track, repair: false);
    return [
      for (final p in log.fixes) [p[1] / 1e5, p[2] / 1e5],
    ];
  }

  Future<void> complete({String? title}) async {
    update();
    if (count < 2 || meters < 10) {
      throw const FormatException(
        'Parcourez au moins 10 m avec le GPS avant d’enregistrer.',
      );
    }
    final previous = name;
    if (mode == SoloMode.destination) _destination = _plan?.title;
    if (title != null && title.trim().isNotEmpty) name = title.trim();
    try {
      await _save(true);
    } catch (_) {
      name = previous;
      rethrow;
    }
    _log = null;
    _plan = null;
    _path.clear();
  }

  Future<void> assign(int? value) async {
    final old = bike;
    bike = value;
    try {
      await _save(true);
    } catch (_) {
      bike = old;
      rethrow;
    }
  }

  Future<void> photo(List<int> jpeg) async {
    final file = File(
      '${dir.path}/photo-${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(jpeg, flush: true);
    photos.add(await temp.rename(file.path));
  }

  Map<String, dynamic> get record => {
    'id': -id,
    'date': date.millisecondsSinceEpoch,
    'title': name,
    'bike': bike,
    'meters': meters,
    'seconds': seconds,
    'ascent': ascent,
    'destination': _destination,
  };

  // The atlas and the private history can ask for the same recording. Keep
  // its points only while a view still uses them, never in a global cache.
  WeakReference<List<List<Point>>>? _preview;
  Future<List<List<Point>>>? _reading;

  List<List<Point>>? get cachedPreview => _preview?.target;

  Future<List<List<Point>>> preview() {
    if (!saved) {
      return Future.value(_sample(_path.length, breaks, (i) => _path[i]));
    }
    final ready = cachedPreview;
    if (ready != null) return Future.value(ready);
    return _reading ??= _readPreview(_track.path, breaks)
        .then((lines) {
          _preview = WeakReference(lines);
          return lines;
        })
        .whenComplete(() => _reading = null);
  }

  // Decode the journal off the UI isolate and only transfer the sampled
  // geometry. A separate static entry point keeps the full ride out of the
  // isolate's closure. The original journal stays intact for details/export.
  static Future<List<List<Point>>> _readPreview(
    String path,
    List<int> breaks,
  ) => Isolate.run(() async {
    final log = await Recording.read(File(path), repair: false);
    return _sample(log.fixes.length, breaks, (i) {
      final p = log.fixes[i];
      return [p[1] / 1e5, p[2] / 1e5];
    });
  });

  static List<List<Point>> _sample(
    int length,
    List<int> breaks,
    Point Function(int) point,
  ) {
    final steps = [
      0,
      ...(breaks.where((i) => i > 0 && i < length).toSet().toList()..sort()),
      length,
    ];
    final stride = math.max(1, (length / 600).ceil());
    return List.unmodifiable([
      for (int s = 1; s < steps.length; s++)
        if (steps[s] - steps[s - 1] >= 2)
          List<Point>.unmodifiable([
            for (int i = steps[s - 1]; i < steps[s] - 1; i += stride)
              List<double>.unmodifiable(point(i)),
            List<double>.unmodifiable(point(steps[s] - 1)),
          ]),
    ]);
  }

  Future<Map<String, dynamic>> outline() async => {
    'id': -id,
    'lines': await preview(),
  };
}
