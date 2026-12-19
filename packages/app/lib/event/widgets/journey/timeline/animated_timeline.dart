/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/theme/spacing.dart';

import 'timeline_step_card.dart';

class AnimatedTimeline extends StatefulWidget {
  final List<EventJourneyStep> steps;
  final Map<int, EventCallerParticipationStepJourney> stepJourneyById;
  final EventDetails eventDetails;
  final void Function(int stepId) onViewOnMap;

  const AnimatedTimeline({
    super.key,
    required this.steps,
    required this.stepJourneyById,
    required this.eventDetails,
    required this.onViewOnMap,
  });

  @override
  State<AnimatedTimeline> createState() => _AnimatedTimelineState();
}

class _AnimatedTimelineState extends State<AnimatedTimeline> {
  final _listKey = GlobalKey<AnimatedListState>();
  late List<EventJourneyStep> _steps;

  @override
  void initState() {
    super.initState();
    _steps = List.from(widget.steps);
  }

  @override
  void didUpdateWidget(AnimatedTimeline old) {
    super.didUpdateWidget(old);
    _syncSteps(widget.steps);
  }

  void _syncSteps(List<EventJourneyStep> newSteps) {
    // Removals — iterate backwards to keep indices stable
    for (int i = _steps.length - 1; i >= 0; i--) {
      if (!newSteps.any((s) => s.id == _steps[i].id)) {
        final removed = _steps.removeAt(i);
        _listKey.currentState?.removeItem(
          i,
          (ctx, anim) => _buildAnimatedItem(ctx, removed, i, anim),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
        );
      }
    }
    // Insertions
    for (int i = 0; i < newSteps.length; i++) {
      if (!_steps.any((s) => s.id == newSteps[i].id)) {
        _steps.insert(i, newSteps[i]);
        _listKey.currentState?.insertItem(
          i,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 300),
        );
      }
    }
    // Keep the server's order when a refresh reorders existing stages.
    _steps = List.of(newSteps);
  }

  Widget _buildAnimatedItem(
    BuildContext context,
    EventJourneyStep step,
    int index,
    Animation<double> animation,
  ) {
    final details = widget.eventDetails;
    final ongoing = details.event.status == EventStatusState.now;
    final current =
        details.currentStepId ??
        widget.steps.where((s) => s.isCurrent).firstOrNull?.id;
    final followCurrent =
        (ongoing || details.canEditJourney) &&
        widget.steps.any((s) => s.id == current);
    final card = Padding(
      padding: EdgeInsets.only(top: index == 0 ? 0 : RideSpacing.gap),
      child: TimelineStepCard(
        key: ValueKey(step.id),
        step: step,
        number: index + 1,
        initialFocus: followCurrent ? step.id == current : index == 0,
        isLive: ongoing && step.id == current,
        eventDetails: details,
        stepJourney: widget.stepJourneyById[step.id],
        onViewOnMap: widget.onViewOnMap,
      ),
    );
    if (MediaQuery.disableAnimationsOf(context)) return card;
    return SizeTransition(
      sizeFactor: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
      child: FadeTransition(opacity: animation, child: card),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedList(
      key: _listKey,
      initialItemCount: _steps.length,
      shrinkWrap: true,
      primary: false,
      padding: EdgeInsets.zero,
      clipBehavior: Clip.none,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index, animation) =>
          _buildAnimatedItem(context, _steps[index], index, animation),
    );
  }
}
