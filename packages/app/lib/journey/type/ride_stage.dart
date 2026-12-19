import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';

/// Live distances refer to the current stage, never to the sum of disjoint GPX files.
class RideStage {
  final int? stepId;
  final int journeyId;
  final int riderId;
  final String file;
  final String title;
  final String end;
  final int index;
  final int count;
  final List<int>? pauses;

  const RideStage._({
    required this.stepId,
    required this.journeyId,
    required this.riderId,
    required this.file,
    required this.title,
    required this.end,
    required this.index,
    required this.count,
    this.pauses,
  });

  static RideStage? current(EventDetails details) {
    final rider = details.callerParticipation;
    if (rider == null || details.event.status != EventStatusState.now) {
      return null;
    }
    final steps = [...details.journeySteps]
      ..sort((a, b) => a.position.compareTo(b.position));
    final i = steps.indexWhere(
      (s) => details.currentStepId == null
          ? s.isCurrent
          : s.id == details.currentStepId,
    );
    final step = i < 0 ? null : steps[i];
    final journey = step?.journey ?? details.currentJourney;
    final file = journey?.file;
    if (journey == null || file == null || file.trim().isEmpty) return null;
    final end = journey.end;
    return RideStage._(
      stepId: step?.id ?? details.currentStepId,
      journeyId: journey.id,
      riderId: rider.userId,
      file: file,
      title: step?.name ?? details.event.name,
      end: end?.cityName ?? end?.placeName ?? 'Arrivée',
      index: i + 1,
      count: steps.length,
      pauses: step?.pauses,
    );
  }

  Map<String, Object> get display => {
    'self': riderId,
    'pauses': ?pauses,
    'stepId': ?stepId,
    'end': end,
    'index': index,
    'count': count,
    'more': index > 0 && index < count,
  };
}
