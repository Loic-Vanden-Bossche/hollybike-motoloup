/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/journey/type/minimal_journey.dart';

import '../../shared/types/json_map.dart';

class EventJourneyStep {
  final int id;
  final int journeyId;
  final int workshopVersion;
  final String? name;
  final int position;
  final bool isCurrent;
  final MinimalJourney journey;
  final List<int>? pauses;
  final String activity;
  final JsonMap? difficulty;

  const EventJourneyStep({
    required this.id,
    required this.journeyId,
    this.workshopVersion = 1,
    required this.name,
    required this.position,
    required this.isCurrent,
    required this.journey,
    this.pauses,
    this.activity = 'moto',
    this.difficulty,
  });

  factory EventJourneyStep.fromJson(JsonMap json) {
    return EventJourneyStep(
      id: json['id'] as int,
      journeyId: json['journey_id'] as int,
      workshopVersion: json['workshop_version'] as int? ?? 1,
      name: json['name'] as String?,
      position: json['position'] as int,
      isCurrent: json['is_current'] as bool,
      activity: json['activity'] as String? ?? 'moto',
      difficulty: json['difficulty'] as JsonMap?,
      pauses: (json['pauses'] as List?)?.cast<int>(),
      journey: MinimalJourney.fromJson(json['journey'] as JsonMap),
    );
  }

  JsonMap toJson() {
    return {
      'id': id,
      'journey_id': journeyId,
      'workshop_version': workshopVersion,
      'name': name,
      'position': position,
      'is_current': isCurrent,
      'pauses': ?pauses,
      'activity': activity,
      'difficulty': ?difficulty,
      'journey': journey.toJson(),
    };
  }
}
