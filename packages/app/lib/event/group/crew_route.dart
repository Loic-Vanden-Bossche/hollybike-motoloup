import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/utils/replay_track.dart';

import 'crew_tracker.dart';

/// Only the requesting rider's position and a published waypoint are sent.
/// Keep this separate from the event API and from sharing a live status.
Future<Map<String, dynamic>> crewLeg(
  Position fix,
  Meeting meeting,
  Future<Map<String, dynamic>> Function(Map<String, dynamic>) route, {
  String activity = 'moto',
}) async {
  final start = Location(fix.longitude, fix.latitude);
  if (!(fix.speed >= 0 &&
          fix.speed < 1 &&
          fix.accuracy >= 0 &&
          fix.accuracy <= 40 &&
          start.x.abs() <= 180 &&
          start.y.abs() <= 85) ||
      DateTime.now().difference(fix.timestamp).abs().inMilliseconds > 6000) {
    throw const FormatException('Vérifiez votre position GPS à l’arrêt.');
  }
  final distance = start.distance(meeting.point);
  if (distance < 30) {
    throw const FormatException(
      'Vous êtes déjà près du point de regroupement.',
    );
  }
  if (distance > 150000) {
    throw const FormatException('Ce point se trouve à plus de 150 km.');
  }
  final result = await route({
    'start': start.coordinates,
    'end': meeting.point.coordinates,
    'profile': 'fast',
    if (activity != 'moto') 'activity': activity,
    'avoidHighways': meeting.avoidHighways,
    'avoidTolls': meeting.avoidTolls,
  });
  if (result['error'] != null ||
      activity != 'moto' && result['cycle'] is! Map) {
    throw const FormatException(
      'Aucune liaison disponible. Vérifiez le réseau et le point proposé.',
    );
  }
  final shape = result['shape'];
  if (shape is! List ||
      shape.length < 2 ||
      shape.length > 30000 ||
      shape.first is! List ||
      shape.last is! List ||
      Location.read(shape.first).distance(start) > 50 ||
      Location.read(shape.last).distance(meeting.point) > 50) {
    throw const FormatException('La liaison ne rejoint pas le point prévu.');
  }
  return {
    'type': 'Feature',
    'geometry': {'type': 'LineString', 'coordinates': shape},
    'properties': {
      'junctions': result['junctions'],
      if (activity != 'moto') 'activity': activity,
      'avoidHighways': meeting.avoidHighways,
      'avoidTolls': meeting.avoidTolls,
    },
  };
}

String prepareCrewLeg(Map<String, dynamic> feature) =>
    prepareReplay(jsonEncode(feature));
