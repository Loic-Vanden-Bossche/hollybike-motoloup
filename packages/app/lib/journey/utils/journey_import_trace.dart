import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:xml/xml_events.dart';

import '../../solo/solo_plan.dart' show Point, metersBetween;

/// Only the sampled display geometry leaves the parsing isolate. Distances use
/// all fixes, without ever measuring a gap between GPX segments.
class JourneyImportTrace {
  final List<List<Point>> lines;
  final int meters;

  const JourneyImportTrace._(this.lines, this.meters);

  static Future<JourneyImportTrace> load(File file) =>
      compute(_read, file.path, debugLabel: 'Aperçu du parcours');

  static JourneyImportTrace _read(String filename) {
    final extension = path.extension(filename).toLowerCase();
    if (extension != '.gpx' && extension != '.geojson') {
      throw const FormatException('Choisissez un fichier GPX ou GeoJSON.');
    }
    final file = File(filename);
    if (file.lengthSync() > 24 * 1024 * 1024) {
      throw const FormatException('Ce fichier dépasse 24 Mo.');
    }
    return parse(file.readAsStringSync(), gpx: extension == '.gpx');
  }

  static JourneyImportTrace parse(String text, {required bool gpx}) {
    final segments = gpx ? _gpx(text) : _geoJson(jsonDecode(text));
    final lines = <List<Point>>[];
    var distance = 0.0;
    for (final line in segments) {
      if (line.length < 2) continue;
      for (var i = 1; i < line.length; i++) {
        distance += metersBetween(line[i - 1], line[i]);
      }
      final count = math.min(line.length, 2048);
      lines.add(
        List.generate(
          count,
          (i) => line[(i * (line.length - 1) / (count - 1)).round()],
        ),
      );
    }
    if (lines.isEmpty || !distance.isFinite || distance <= 0) {
      throw const FormatException('Aucun tracé utilisable dans ce fichier.');
    }
    return JourneyImportTrace._(lines, distance.round());
  }
}

Point _point(Object? raw) {
  if (raw is List && raw.length >= 2 && raw[0] is num && raw[1] is num) {
    final x = (raw[0] as num).toDouble(), y = (raw[1] as num).toDouble();
    if (x.abs() <= 180 && y.abs() <= 90) return [x, y];
  }
  throw const FormatException('Coordonnées du parcours invalides.');
}

Iterable<List<Point>> _geoJson(Map data) sync* {
  switch (data['type']) {
    case 'FeatureCollection':
      for (final feature in data['features'] as List) {
        yield* _geoJson(feature);
      }
    case 'Feature':
      if (data['geometry'] != null) yield* _geoJson(data['geometry']);
    case 'LineString':
      yield (data['coordinates'] as List).map(_point).toList();
    case 'MultiLineString':
      for (final line in data['coordinates'] as List) {
        yield (line as List).map(_point).toList();
      }
  }
}

Iterable<List<Point>> _gpx(String text) {
  final tracks = <List<Point>>[], routes = <List<Point>>[];
  final events = parseEvents(
    text,
    validateDocument: true,
    validateAttributes: true,
    validateNesting: true,
    withParent: true,
  );
  for (final element in events.whereType<XmlStartElementEvent>()) {
    final parent = element.parent;
    if (parent == null && element.localName != 'gpx') {
      throw const FormatException('Document GPX attendu.');
    }
    final track =
        parent?.localName == 'trkseg' &&
        parent?.parent?.localName == 'trk' &&
        parent?.parent?.parent?.localName == 'gpx';
    final route =
        parent?.localName == 'rte' && parent?.parent?.localName == 'gpx';
    if (element.localName == 'trkseg' &&
        parent?.localName == 'trk' &&
        parent?.parent?.localName == 'gpx') {
      tracks.add([]);
    } else if (element.localName == 'rte' && parent?.localName == 'gpx') {
      routes.add([]);
    } else if (track && element.localName == 'trkpt' ||
        route && element.localName == 'rtept') {
      (track ? tracks : routes).last.add(
        _point([
          double.tryParse(element.getAttribute('lon') ?? ''),
          double.tryParse(element.getAttribute('lat') ?? ''),
        ]),
      );
    }
  }
  // The API also serializes tracks before routes and retains waypoints as
  // separate points, never as extra straight-line legs.
  return tracks.followedBy(routes);
}
