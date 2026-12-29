import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/notification/permission.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:share_plus/share_plus.dart';

import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journal_transfer.dart';
import 'pack.dart';
import 'tiles.dart';

Future<Directory> recordingRoot(SessionKey session) async => Directory(
  '${(await getApplicationSupportDirectory()).path}/offline-v1/${accountFolder(session)}',
);

// The session directory changes on re-login. Personal rides live under the
// stable, verified server and user ID, separate from club synchronization.
Directory personalRoot(Directory root, SessionKey session, int owner) {
  final id = sha256.convert(utf8.encode(jsonEncode([session.host, owner])));
  return Directory('${root.parent.path}/personal-$id');
}

Future<int> departureBike(SessionKey session, int owner) async {
  final prefs = await FuelPreferences('fuel.${session.host}.$owner').read();
  final signature = prefs['garage'];
  if (signature is String) {
    try {
      final bike = jsonDecode(signature);
      if (bike is List &&
          bike.isNotEmpty &&
          bike.first is int &&
          bike.first > 0) {
        return bike.first;
      }
    } on FormatException {
      // Never substitute a different motorcycle on upload.
    }
  }
  return 0;
}

/// No token or profile details in the journal. Only an explicit Finish makes a
/// draft eligible for sync. A torn last line never invalidates previous fixes.
class Recording {
  // 48 h at the fastest supported cadence. Storage and upload windows
  // are intentionally independent of this guard against runaway recordings.
  static const maxPoints = 86400;
  static const partPoints = 8000;
  bool get full => fixes.length >= maxPoints;
  static const fullMessage =
      'Journal plein (86 400 points). Terminez et enregistrez ce trajet avant d’en démarrer un autre.';
  final File file;
  final Json meta;
  final List<List<int>> fixes;
  Recording(this.file, this.meta, this.fixes);

  int _firstSize = partPoints;
  final _resumes = <int>{};
  final _gaps = <int>[];
  int _examined = 1;
  JournalProgress? progress;
  String get _base => file.path.replaceFirst(RegExp(r'\.(open|ready)$'), '');
  File get _marker => File('$_base.progress');
  File _part(int number) => number == 0 ? file : File('$_base.part-$number');
  int _index(int count) =>
      count < _firstSize ? 0 : 1 + (count - _firstSize) ~/ partPoints;

  /// Index of the first fix after each interruption. Storage boundaries
  /// deliberately do not break a continuous line.
  List<int> get gaps {
    while (_examined < fixes.length) {
      final i = _examined++, a = fixes[i - 1], b = fixes[i];
      final dt = b[0] - a[0];
      final jump =
          dt <= 120000 &&
          Geolocator.distanceBetween(
                a[2] / 1e5,
                a[1] / 1e5,
                b[2] / 1e5,
                b[1] / 1e5,
              ) >
              math.max(100, dt * .1);
      if (_resumes.contains(i) || dt > 120000 || jump) _gaps.add(i);
    }
    return List.unmodifiable(_gaps);
  }

  /// Explicitly resume without pretending that the gap was travelled.
  Future<void> startSection() async {
    final at = fixes.length;
    if (isPersonal || pending || at == 0 || _resumes.contains(at)) return;
    await _part(_index(at - 1))
        .writeAsString('#pause\n', mode: FileMode.append, flush: true);
    _resumes.add(at);
  }

  void refreshFrom(Recording copy) {
    fixes
      ..clear()
      ..addAll(copy.fixes);
    _resumes
      ..clear()
      ..addAll(copy._resumes);
    _firstSize = copy._firstSize;
    _gaps.clear();
    _examined = 1;
  }

  bool get isPersonal => meta['personal'] == true;
  // Positive identifiers are reserved for club events.
  int get event => isPersonal ? 0 : meta['event'];
  int? get step => meta['step'];
  bool get shared => meta['shared'] == true;
  String get filename => file.uri.pathSegments.last;

  // Pass only a basename to the background engine. Resolve it in the
  // authenticated account's directory, never in another owner's storage.
  Future<void> select(SessionKey key) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString('live.${accountFolder(key)}', filename)) {
      throw const FileSystemException('Journal GPS indisponible');
    }
  }

  static Future<Recording?> selected(SessionKey key, int event) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final name = prefs.getString('live.${accountFolder(key)}');
    if (name == null || !RegExp(r'^gps-\d+\.open$').hasMatch(name)) return null;
    final file = File('${(await recordingRoot(key)).path}/$name');
    if (!await file.exists()) return null;
    final log = await read(file);
    return log.shared && log.event == event ? log : null;
  }

  bool get pending => file.path.endsWith('.ready');
  String get name => meta['name'];
  String get body => jsonEncode({
    'owner': meta['owner'],
    'event': event,
    'step': step,
    'points': fixes,
    if (meta['format'] == 2 && meta['route'] != null) 'route': meta['route'],
    if (_resumes.isNotEmpty)
      'breaks': _resumes.where((i) => i < fixes.length).toList(),
    if (meta.containsKey('bike')) 'bike': meta['bike'],
    if (meta.containsKey('cycle')) ...{
      'cycle': meta['cycle'],
      'activity': meta['activity'],
    },
    if (shared) 'shared': true,
  });

  static Future<Recording> personal(
    Directory directory,
    String name, {
    Map<String, dynamic>? cycle,
  }) async {
    final meta = {
      'name': name,
      'personal': true,
      if (cycle != null) ...{'activity': cycle['activity'], 'cycle': cycle},
    };
    final file = File('${directory.path}/track.open');
    await file.writeAsString('${jsonEncode(meta)}\n', flush: true);
    return Recording(file, meta, []);
  }

  static Future<Recording> begin(
    Directory root,
    int owner,
    int event,
    int? step,
    String name, {
    int? bike,
    Map<String, dynamic>? cycle,
    bool shared = false,
    int? route,
    int? revision,
  }) async {
    final meta = {
      'format': 2,
      'owner': owner,
      'event': event,
      'step': step,
      'name': name,
      'bike': ?(cycle == null ? bike : 0),
      if (cycle != null) ...{'activity': cycle['activity'], 'cycle': cycle},
      if (shared) 'shared': true,
      'route': ?route,
      'revision': ?revision,
    };
    final file = File(
      '${root.path}/gps-${DateTime.now().microsecondsSinceEpoch}.open',
    );
    await file.writeAsString('${jsonEncode(meta)}\n', flush: true);
    return Recording(file, meta, []);
  }

  static Future<Recording> read(File file, {bool repair = true}) async {
    final log = Recording(file, {}, []);
    var part = 0;
    while (true) {
      final source = log._part(part);
      final raw = await source.readAsString();
      final last = raw.lastIndexOf('\n');
      if (last < 0 && part == 0) throw const FormatException();
      final lines = last < 0 ? <String>[] : raw.substring(0, last).split('\n');
      if (part == 0) log.meta.addAll(jsonDecode(lines.first));
      final before = log.fixes.length;
      for (final line in lines.skip(part == 0 ? 1 : 0)) {
        if (line == '#pause') {
          log._resumes.add(log.fixes.length);
        } else {
          log.fixes.add((jsonDecode(line) as List).cast<int>());
        }
      }
      if (part == 0) log._firstSize = math.max(partPoints, log.fixes.length);
      final next = await log._part(part + 1).exists();
      if (log.fixes.length > maxPoints ||
          next && log.fixes.length - before < partPoints ||
          part > 0 && log.fixes.length - before > partPoints) {
        throw const FormatException('Partie GPS incomplète.');
      }
      if (last < raw.length - 1) {
        if (log.pending || next) throw const FormatException();
        if (repair) {
          final handle = await source.open(mode: FileMode.append);
          try {
            await handle.truncate(
              utf8.encode(raw.substring(0, last + 1)).length,
            );
          } finally {
            await handle.close();
          }
        }
      }
      if (!next) {
        // Do not resume a damaged draft at the first missing file and
        // accidentally join it to later, previously recorded positions.
        if (log.fixes.length - before >= partPoints) {
          for (var n = part + 2; n <= maxPoints ~/ partPoints; n++) {
            if (await log._part(n).exists()) {
              throw const FormatException('Partie GPS manquante.');
            }
          }
        }
        break;
      }
      part++;
    }
    if (log.pending) {
      final count = File('${log._base}.count');
      if (await count.exists() &&
          int.tryParse(await count.readAsString()) != log.fixes.length) {
        throw const FormatException('Partie GPS manquante.');
      }
      log.progress = await savedProgress(log._marker);
    }
    return log;
  }

  /// Copy continuation files before publishing the entry in the new session.
  /// A failed copy always leaves the complete original recording usable.
  Future<Recording> moveDraft(File target) async {
    if (pending || isPersonal) throw StateError('Journal non transférable');
    final moved = Recording(target, meta, []);
    final last = _index(fixes.length - 1);
    for (var part = 1; part <= last; part++) {
      await _part(part).copy(moved._part(part).path);
    }
    await file.rename(target.path);
    for (var part = 1; part <= last; part++) {
      await _part(part).delete();
    }
    return moved..refreshFrom(this);
  }

  Future<void> erase() async {
    final last = _index(fixes.length - 1);
    await file.delete();
    for (final extra in [
      for (var i = 1; i <= last; i++) _part(i),
      File('$_base.count'),
      _marker,
    ]) {
      if (await extra.exists()) await extra.delete();
    }
  }

  StreamSubscription<UserAccelerometerEvent>? _motion;
  UserAccelerometerEvent? _sample;

  /// The phone supplies acceleration with gravity already removed. Keep one
  /// fresh magnitude per GPS fix, never raw motion streams or fabricated zeros.
  void startMotion([Stream<UserAccelerometerEvent>? events]) {
    if (!isPersonal || _motion != null) return;
    if (events == null && !Platform.isAndroid && !Platform.isIOS) return;
    try {
      final stream =
          events ??
          userAccelerometerEventStream(
            samplingPeriod: const Duration(milliseconds: 200),
          );
      _motion = stream.listen(
        (event) => _sample = event,
        onError: (Object _) => _sample = null,
        cancelOnError: true,
      );
    } catch (_) {
      // Sensor availability must never prevent starting the GPS journal.
    }
  }

  Future<void> stopMotion() async {
    final previous = _motion;
    _motion = null;
    _sample = null;
    try {
      await previous?.cancel();
    } catch (_) {
      // GPS files still need to be flushed if the sensor is disconnected.
    }
  }

  int? _acceleration(DateTime time) {
    final e = _sample;
    if (e == null ||
        time.difference(e.timestamp).abs() > const Duration(seconds: 1)) {
      return null;
    }
    final a = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    return a.isFinite && a <= 35 ? (a * 100).round() : null;
  }

  /// Called serially by the foreground location stream.
  Future<bool> append(Position p) async {
    if (pending || full) throw StateError('Journal fermé');
    final time = p.timestamp.millisecondsSinceEpoch;
    if (fixes.isNotEmpty && time - fixes.last[0] < 2000) return false;
    if (!p.longitude.isFinite ||
        !p.latitude.isFinite ||
        p.longitude.abs() > 180 ||
        p.latitude.abs() > 85 ||
        !p.accuracy.isFinite ||
        p.accuracy < 0 ||
        p.accuracy > 150) {
      return false;
    }
    final next = [
      time,
      (p.longitude * 1e5).round(),
      (p.latitude * 1e5).round(),
      p.altitude.isFinite ? (p.altitude.clamp(-1000, 12000) * 10).round() : 0,
      (p.accuracy * 10).round(),
      p.speed.isFinite && p.speed >= 0 && p.speed <= 150
          ? (p.speed * 100).round()
          : -1,
      if (isPersonal) ?_acceleration(p.timestamp),
    ];
    await _part(_index(fixes.length)).writeAsString(
      '${jsonEncode(next)}\n',
      mode: FileMode.append,
      flush: true,
    );
    fixes.add(next);
    return true;
  }

  Future<Recording> finish() async {
    if (isPersonal || pending || fixes.length < 2) {
      throw StateError('Tracé incomplet');
    }
    if (fixes.length > _firstSize) {
      await File('$_base.count').writeAsString('${fixes.length}', flush: true);
    }
    final sealed = await file.rename(
      file.path.replaceFirst(RegExp(r'\.open$'), '.ready'),
    );
    return Recording(sealed, meta, fixes)
      .._firstSize = _firstSize
      .._resumes.addAll(_resumes);
  }

  Future<void> sync(
    Endpoint api,
    bool Function() active,
    void Function() changed,
  ) async {
    if (isPersonal || !pending) throw StateError('Trajet non terminé');
    if (fixes.length <= partPoints) {
      return upload((content) => api('/rider/recordings', content));
    }
    final owner = meta['owner'] as int;
    final transfer = await _prepare(this, owner, _marker);
    await transfer.send(
      api,
      active: active,
      changed: (next) {
        progress = next;
        changed();
      },
    );
  }

  static Future<JournalTransfer> _prepare(
    Recording log,
    int owner,
    File marker,
  ) => Isolate.run(() => JournalTransfer(owner, utf8.encode(log.body), marker));

  Future<void> upload(EndpointSend send) async {
    if (isPersonal || !pending) throw StateError('Trajet non terminé');
    final content = body;
    final response = await send(content);
    if (response['digest'] != sha256.convert(utf8.encode(content)).toString() ||
        response['journey'] is! int ||
        response['journey'] <= 0) {
      throw const FormatException('Accusé de réception incorrect');
    }
  }

  String get gpx => toGpx(includeTime: !isPersonal);

  String toGpx({required bool includeTime, List<int> breaks = const []}) {
    final xml = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?><gpx xmlns="http://www.topografix.com/GPX/1/1" version="1.1" creator="HollyBike"><trk><trkseg>',
    );
    final cuts = {...breaks, ...gaps};
    for (final (index, p) in fixes.indexed) {
      if (index > 0 && cuts.contains(index)) xml.write('</trkseg><trkseg>');
      xml.write(
        '<trkpt lat="${p[2] / 1e5}" lon="${p[1] / 1e5}"><ele>${p[3] / 10}</ele>',
      );
      if (includeTime) {
        final time = DateTime.fromMillisecondsSinceEpoch(
          p[0],
          isUtc: true,
        ).toIso8601String();
        xml.write('<time>$time</time>');
      }
      xml.write('</trkpt>');
    }
    return '$xml</trkseg></trk></gpx>';
  }

  Future<void> export() async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(gpx)),
            mimeType: 'application/gpx+xml',
          ),
        ],
        fileNameOverrides: ['HollyBike-$event.gpx'],
      ),
    );
  }
}

typedef EndpointSend = Future<Json> Function(String);
typedef StartGps = Future<Stream<Position>> Function();

Future<void> authorizeLocalGps() async {
  if (!await Geolocator.isLocationServiceEnabled() ||
      !(await Permission.locationWhenInUse.request()).isGranted ||
      !(await NotificationAccess.request()).isGranted) {
    throw const FormatException(
      'Activez le GPS et autorisez la localisation et les notifications.',
    );
  }
}

Future<Stream<Position>> startLocalGps() async {
  await authorizeLocalGps();
  return Geolocator.getPositionStream(
    locationSettings: AndroidSettings(
      forceLocationManager: true,
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 1),
    ),
  );
}
