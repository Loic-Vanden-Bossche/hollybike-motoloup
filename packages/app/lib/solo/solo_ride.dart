import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/cycling/cycle_profile.dart';

import 'solo_plan.dart';

/// Published club routes contain coordinates only. Personal photos, dates,
/// speed, bike, device and membership never belong to that payload.
class SoloRide {
  final Directory dir;
  final int id, owner;
  String name;
  final SoloMode mode;
  int? bike;
  CycleProfile? cycle, _syncedCycle;
  String get activity => cycle?.activity ?? 'moto';
  int meters, seconds, ascent;
  // Absent on pre-sync journals. These remain local until their owner
  // explicitly imports them. Zero means saved but not yet acknowledged.
  int? _revision, _syncedBike;
  bool _missingTrack = false;
  bool get missingTrack => _missingTrack;
  int? get revision => _revision;
  bool get synced =>
      (_revision ?? 0) > 0 &&
      bike == _syncedBike &&
      jsonEncode(cycle) == jsonEncode(_syncedCycle);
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
  bool get full => journal?.full == true;
  bool get nearlyFull => !saved && !full && count >= Recording.maxPoints - 500;

  // A stale speed must never turn a moving bike into a confirmed stop.
  // Match guidance freshness, accuracy and speed thresholds.
  bool hasReliableFix(int now) {
    final fix = journal?.fixes.lastOrNull;
    if (fix == null || breaks.lastOrNull == count) return false;
    final age = now - fix.first;
    return age >= -2000 && age <= 10000 && fix[4] > 0 && fix[4] <= 250;
  }

  bool stoppedAt(int now) {
    if (!hasReliableFix(now) ||
        (speed ?? double.infinity) > (cycle == null ? 5.4 : 1)) {
      return false;
    }
    // Some devices report zero speed while coordinates keep moving.
    final samples = journal!.fixes;
    final i = samples.length - 1;
    if (i == 0 || breaks.lastOrNull == i) return true;
    final previous = samples[i - 1], current = samples[i];
    if (current.first - previous.first >= 10000) return true;
    final delta = metersBetween(
      [previous[1] / 1e5, previous[2] / 1e5],
      [current[1] / 1e5, current[2] / 1e5],
    );
    return delta <= math.max(6, (previous[4] + current[4]) / 10);
  }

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
    final log = await Recording.personal(
      dir,
      name,
      cycle: plan.cycle?.toJson(),
    );
    final ride = SoloRide._(
      dir,
      id,
      owner,
      name,
      plan.mode,
      plan.cycle == null ? bike : null,
      0,
      0,
      0,
      [],
      [],
      log,
      plan,
    );
    ride.cycle = plan.cycle;
    await File('${dir.path}/plan.json')
        .writeAsString(jsonEncode(plan), flush: true);
    await ride._save(false);
    return ride;
  }

  static Future<SoloRide> read(Directory dir, {bool repair = true}) async {
    final json = jsonDecode(await File('${dir.path}/ride.json').readAsString());
    final photos = <File>[];
    var hasTrack = false;
    await for (final entry in dir.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (name == 'track.open') hasTrack = true;
      if (RegExp(r'^photo-\d+\.jpg$').hasMatch(name)) photos.add(entry);
    }
    photos.sort((a, b) => a.path.compareTo(b.path));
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
    ride._revision = json['privateRevision'];
    ride._syncedBike = json['syncedBike'];
    ride.cycle = CycleProfile.read(json);
    if (json['syncedCycle'] is Map) {
      ride._syncedCycle = CycleProfile.fromJson(json['syncedCycle']);
    }
    ride._missingTrack = !hasTrack;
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

  Map<String, dynamic> get _fields => {
    'name': name,
    'mode': mode.name,
    'destination': _destination,
    'bike': bike,
    if (cycle != null) ...{'activity': activity, 'cycle': cycle!.toJson()},
    'meters': meters,
    'seconds': seconds,
    'ascent': ascent,
    'breaks': breaks,
  };

  Future<void> _save(bool saved) async {
    final temp = File('${_summary.path}.new');
    await temp.writeAsString(
      jsonEncode({
        'id': id,
        'owner': owner,
        ..._fields,
        'saved': saved,
        if (_revision != null) 'privateRevision': _revision,
        if (_revision != null) 'syncedBike': _syncedBike,
        if (_revision != null) 'syncedCycle': ?_syncedCycle?.toJson(),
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

  Future<Uint8List> gpxBytes({bool includeTime = false}) {
    if (!saved) throw StateError('Balade en cours');
    final file = _track;
    final cuts = List<int>.of(breaks);
    return Isolate.run(() async {
      final log = await Recording.read(file, repair: false);
      if (!log.isPersonal || log.fixes.length < 2) {
        throw const FormatException();
      }
      return utf8.encode(log.toGpx(includeTime: includeTime, breaks: cuts));
    });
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
    _revision = 0;
    try {
      await _save(true);
    } catch (_) {
      name = previous;
      _revision = null;
      rethrow;
    }
    _log = null;
    _plan = null;
    _path.clear();
  }

  // An acknowledgement may arrive while the rider changes motorcycle.
  // Serialize just the small metadata writes, never a network round trip.
  Future<void> _writing = Future.value();
  Future<void> _edit(void Function() change) {
    final write = _writing.then((_) async {
      if (!saved) throw StateError('Balade en cours');
      final old = (bike, _revision, _syncedBike, cycle, _syncedCycle);
      change();
      try {
        await _save(true);
      } catch (_) {
        bike = old.$1;
        _revision = old.$2;
        _syncedBike = old.$3;
        cycle = old.$4;
        _syncedCycle = old.$5;
        rethrow;
      }
    });
    _writing = write.catchError((Object _) {});
    return write;
  }

  Future<void> assign(int? value) => _edit(() {
    if (cycle != null) {
      throw StateError('Corrigez la pratique avant de choisir une moto.');
    }
    bike = value;
  });
  Future<void> correct(CycleProfile? profile, {int? motorcycle}) => _edit(() {
    cycle = profile;
    bike = profile == null ? motorcycle : null;
  });
  Future<void> approveImport() => _edit(() => _revision ??= 0);

  Future<void> acknowledge(
    int revision,
    int? remoteBike, {
    bool pull = false,
    CycleProfile? remoteCycle,
  }) => _edit(() {
    if (pull && synced) {
      bike = remoteCycle == null ? remoteBike : null;
      cycle = remoteCycle;
    }
    _revision = revision;
    _syncedBike = remoteCycle == null ? remoteBike : null;
    _syncedCycle = remoteCycle;
  });

  // Keep the private journal separate from trace(), used by the public
  // club-copy flow. No photos, plan, file paths or club state are uploaded.
  Future<String> privatePayload() {
    if (!saved || _revision == null) throw StateError('Envoi non autorisé');
    final file = _track;
    final fields = _fields;
    if (cycle != null) {
      fields['bike'] = 0;
    } else if (_syncedCycle != null) {
      fields['activity'] = 'moto';
    }
    final header = {'owner': owner, 'revision': _revision};
    return Isolate.run(() async {
      final journal = await Recording.read(file, repair: false);
      if (!journal.isPersonal || journal.fixes.length < 2) {
        throw const FormatException('Journal incomplet');
      }
      return jsonEncode({
        ...header,
        'ride': {...fields, 'fixes': journal.fixes},
      });
    });
  }

  // An interrupted first POST can leave a copy on the server even though
  // this device has no receipt. Verify identity before merging a bike edit.
  Future<bool> matchesPrivate(Map<String, dynamic> remote) {
    final file = _track;
    final fields = _fields
      ..remove('bike')
      ..remove('cycle')
      ..remove('activity');
    return Isolate.run(() async {
      for (final entry in fields.entries) {
        if (jsonEncode(entry.value) != jsonEncode(remote[entry.key])) {
          return false;
        }
      }
      final journal = await Recording.read(file, repair: false);
      return journal.isPersonal &&
          jsonEncode(journal.fixes) == jsonEncode(remote['fixes']);
    });
  }

  /// Downloads never overwrite a local journal, especially a draft or an
  /// unreadable legacy recording. Publish only after both files are flushed.
  static Future<SoloRide> restorePrivate(
    Directory root,
    int owner,
    int id,
    int revision,
    Map<String, dynamic> data,
  ) async {
    final target = Directory('${root.path}/solo-$id');
    final stage = await root.createTemp('restore-');
    try {
      await _writeDownload(stage, owner, id, revision, data);
      if (await target.exists()) {
        throw const FormatException('Balade déjà présente');
      }
      return await read(await stage.rename(target.path), repair: false);
    } finally {
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  }

  // Recover a missing file from an acknowledged backup without touching
  // local photos, draft links or a newer motorcycle assignment.
  Future<void> restoreTrack(int revision, Map<String, dynamic> data) async {
    if (!_missingTrack || (_revision ?? 0) <= 0) return;
    final stage = await dir.parent.createTemp('restore-');
    try {
      await _writeDownload(stage, owner, id, revision, data);
      if (!await _track.exists()) {
        await File('${stage.path}/track.open').rename(_track.path);
      }
      _missingTrack = false;
    } finally {
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  }

  static Future<void> _writeDownload(
    Directory stage,
    int owner,
    int id,
    int revision,
    Map<String, dynamic> data,
  ) => Isolate.run(() async {
    final fixes = data['fixes'] as List;
    final breaks = (data['breaks'] as List).cast<int>();
    final ride =
        SoloRide._(
            stage,
            id,
            owner,
            data['name'],
            SoloMode.values.byName(data['mode']),
            data['bike'],
            data['meters'],
            data['seconds'],
            data['ascent'],
            [],
            breaks,
            null,
            null,
          )
          .._destination = data['destination']
          .._revision = revision
          .._syncedBike = data['bike'];
    ride.cycle = ride._syncedCycle = CycleProfile.read(data);
    if (ride.cycle != null) ride.bike = ride._syncedBike = null;
    if (fixes.length < 2 ||
        fixes.length > Recording.maxPoints ||
        breaks.any((b) => b <= 0 || b > fixes.length) ||
        ride.meters < 0 ||
        ride.seconds < 0 ||
        ride.ascent < 0) {
      throw const FormatException('Balade incomplète');
    }
    final text = StringBuffer()
      ..writeln(jsonEncode({'name': ride.name, 'personal': true}));
    int? previous;
    for (final row in fixes) {
      final p = (row as List).cast<int>();
      if ((p.length != 6 && p.length != 7) ||
          (p.length == 7 && (p[6] < 0 || p[6] > 3500)) ||
          (previous != null && p.first <= previous) ||
          p[1].abs() > 18000000 ||
          p[2].abs() > 8500000 ||
          p[3] < -10000 ||
          p[3] > 120000 ||
          p[4] < 0 ||
          p[4] > 1500 ||
          p[5] < -1 ||
          p[5] > 15000) {
        throw const FormatException('Point GPS invalide');
      }
      previous = p.first;
      text.writeln(jsonEncode(p));
    }
    await ride._track.writeAsString(text.toString(), flush: true);
    await ride._save(true);
  });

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
    if (cycle != null) ...{'activity': activity, 'cycle': cycle!.toJson()},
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
