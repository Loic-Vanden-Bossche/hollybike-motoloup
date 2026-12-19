import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import 'tiles.dart';

/// No token or profile details in the journal. Only an explicit Finish makes a
/// draft eligible for sync. A torn last line never invalidates previous fixes.
class Recording {
  final File file;
  final Json meta;
  final List<List<int>> fixes;
  Recording(this.file, this.meta, this.fixes);

  int get event => meta['event'];
  int? get step => meta['step'];
  bool get pending => file.path.endsWith('.ready');
  String get name => meta['name'];
  String get body => jsonEncode({
    'owner': meta['owner'],
    'event': event,
    'step': step,
    'points': fixes,
  });

  static Future<Recording> begin(
    Directory root,
    int owner,
    int event,
    int? step,
    String name,
  ) async {
    final meta = {'owner': owner, 'event': event, 'step': step, 'name': name};
    final file = File(
      '${root.path}/gps-${DateTime.now().microsecondsSinceEpoch}.open',
    );
    await file.writeAsString('${jsonEncode(meta)}\n', flush: true);
    return Recording(file, meta, []);
  }

  static Future<Recording> read(File file) async {
    final raw = await file.readAsString();
    final last = raw.lastIndexOf('\n');
    if (last < 0) throw const FormatException();
    final lines = raw.substring(0, last).split('\n');
    final fixes = [
      for (final line in lines.skip(1)) (jsonDecode(line) as List).cast<int>(),
    ];
    if (last < raw.length - 1) {
      if (file.path.endsWith('.ready')) throw const FormatException();
      final handle = await file.open(mode: FileMode.append);
      try {
        await handle.truncate(utf8.encode(raw.substring(0, last + 1)).length);
      } finally {
        await handle.close();
      }
    }
    return Recording(file, jsonDecode(lines.first), fixes);
  }

  /// Called serially by the foreground location stream.
  Future<bool> append(Position p) async {
    if (pending || fixes.length >= 16000) throw StateError('Journal fermé');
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
    ];
    await file.writeAsString(
      '${jsonEncode(next)}\n',
      mode: FileMode.append,
      flush: true,
    );
    fixes.add(next);
    return true;
  }

  Future<Recording> finish() async {
    if (pending || fixes.length < 2) throw StateError('Tracé incomplet');
    final sealed = await file.rename(
      file.path.replaceFirst(RegExp(r'\.open$'), '.ready'),
    );
    return Recording(sealed, meta, fixes);
  }

  Future<void> upload(EndpointSend send) async {
    if (!pending) throw StateError('Trajet non terminé');
    final content = body;
    final response = await send(content);
    if (response['digest'] != sha256.convert(utf8.encode(content)).toString() ||
        response['journey'] is! int ||
        response['journey'] <= 0) {
      throw const FormatException('Accusé de réception incorrect');
    }
  }

  String get gpx {
    final xml = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?><gpx xmlns="http://www.topografix.com/GPX/1/1" version="1.1" creator="HollyBike"><trk><trkseg>',
    );
    for (final p in fixes) {
      final time = DateTime.fromMillisecondsSinceEpoch(
        p[0],
        isUtc: true,
      ).toIso8601String();
      xml.write(
        '<trkpt lat="${p[2] / 1e5}" lon="${p[1] / 1e5}"><ele>${p[3] / 10}</ele><time>$time</time></trkpt>',
      );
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

Future<Stream<Position>> startLocalGps() async {
  if (!await Geolocator.isLocationServiceEnabled() ||
      !(await Permission.locationWhenInUse.request()).isGranted ||
      !(await Permission.notification.request()).isGranted) {
    throw const FormatException(
      'Activez le GPS et autorisez la localisation et les notifications.',
    );
  }
  return Geolocator.getPositionStream(
    locationSettings: AndroidSettings(
      forceLocationManager: true,
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'HollyBike · GPS hors connexion',
        notificationText:
            'Enregistrement sur cet appareil. Ouvrez la balade pour terminer.',
        notificationIcon: AndroidResource(
          name: 'ic_stat_hollybike',
          defType: 'drawable',
        ),
        enableWakeLock: true,
        setOngoing: true,
      ),
    ),
  );
}
