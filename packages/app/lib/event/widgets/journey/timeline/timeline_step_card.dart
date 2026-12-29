import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/workshop/workshop_page.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/widgets/details/route_figures.dart';
import 'package:hollybike/event/widgets/details/event_expansion.dart';
import 'package:hollybike/event/widgets/journey/journey_modal.dart';
import 'package:hollybike/journey/widgets/journey_image.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/user_journey/widgets/user_journey_modal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/offline/entry.dart';

import 'timeline_step_actions_menu.dart';

/// Opening a stage is local to the reader. Only the organizer menu can change
/// the group's current stage. Keep other previews open so the scroll stays put.
class TimelineStepCard extends StatefulWidget {
  final EventJourneyStep step;
  final int number;
  final bool initialFocus;
  final bool isLive;
  final EventCallerParticipationStepJourney? stepJourney;
  final EventDetails eventDetails;
  final void Function(int stepId) onViewOnMap;

  const TimelineStepCard({
    super.key,
    required this.step,
    required this.number,
    required this.initialFocus,
    required this.isLive,
    required this.stepJourney,
    required this.eventDetails,
    required this.onViewOnMap,
  });

  @override
  State<TimelineStepCard> createState() => _TimelineStepCardState();
}

class _TimelineStepCardState extends State<TimelineStepCard> {
  late bool _open = widget.initialFocus;
  EventJourneyStep get step => widget.step;

  @override
  void didUpdateWidget(TimelineStepCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFocus != oldWidget.initialFocus) {
      _open = widget.initialFocus;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final name = step.name?.trim();
    final live = widget.isLive;
    final status = [
      if (live)
        'En cours'
      else if (widget.eventDetails.canEditJourney && step.isCurrent)
        'Étape active',
      if (!_open && step.journey.totalDistance != null)
        step.journey.distanceLabel,
      ?step.journey.readablePartialLocation,
      if (!_open && widget.stepJourney?.journey != null) 'Mon trajet',
    ].join('  ·  ');
    return Material(
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      animationDuration: duration,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: _open
              ? scheme.secondary.withValues(alpha: .38)
              : scheme.onPrimary.withValues(alpha: .14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  expanded: _open,
                  child: InkWell(
                    onTap: () => setState(() => _open = !_open),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 14, 12, 14),
                      child: Row(
                        spacing: 10,
                        children: [
                          AnimatedContainer(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            decoration: BoxDecoration(
                              color: _open
                                  ? scheme.secondary
                                  : scheme.secondary.withValues(alpha: .11),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            padding: const EdgeInsets.all(5),
                            alignment: Alignment.center,
                            child: Text(
                              '${widget.number}',
                              semanticsLabel: 'Étape ${widget.number}',
                              style: TextStyle(
                                color: _open
                                    ? scheme.onSecondary
                                    : scheme.secondary,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 3,
                              children: [
                                Text(
                                  name == null || name.isEmpty
                                      ? 'Étape ${widget.number}'
                                      : name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    height: 1.28,
                                    color: scheme.onPrimary,
                                  ),
                                ),
                                if (status.isNotEmpty)
                                  Text(
                                    status,
                                    style: TextStyle(
                                      color: live
                                          ? scheme.secondary
                                          : scheme.onPrimaryContainer,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          AnimatedRotation(
                            turns: _open ? .5 : 0,
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: scheme.secondary,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.eventDetails.canEditJourney)
                TimelineStepActionsMenu(
                  step: step,
                  eventDetails: widget.eventDetails,
                ),
            ],
          ),
          EventExpansion(open: _open, child: _preview(context, scheme)),
        ],
      ),
    );
  }

  Widget _preview(BuildContext context, ColorScheme scheme) {
    final route = step.journey;
    void goToMap() => widget.onViewOnMap(step.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (route.previewImage?.isNotEmpty == true ||
              route.previewImageLight?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: AspectRatio(
                  aspectRatio: JourneyImage.aspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      JourneyImage(
                        imageKey: route.previewImageKey,
                        imageUrl: route.previewImage,
                        lightImageUrl: route.previewImageLight,
                      ),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          excludeFromSemantics: true,
                          onTap: goToMap,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          RouteFigures(
            distance: route.totalDistance == null ? null : route.distanceLabel,
            gain: route.totalElevationGain,
            loss: route.totalElevationLoss,
          ),
          const SizedBox(height: RideSpacing.small),
          Divider(height: 1, color: scheme.onPrimary.withValues(alpha: .1)),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: scheme.onPrimary),
                onPressed: () => showModalBottomSheet(
                  backgroundColor: Colors.transparent,
                  isScrollControlled: true,
                  context: context,
                  builder: (_) => JourneyModal(
                    details: widget.eventDetails,
                    journey: route,
                    stepId: step.id,
                    onViewOnMap: widget.onViewOnMap,
                  ),
                ),
                child: const Text('Détails'),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: scheme.secondary),
                onPressed: goToMap,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text(
                  'Voir sur la carte',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          if (widget.eventDetails.isParticipating)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.edit_road_rounded, color: scheme.secondary),
              title: const Text('Contributions'),
              subtitle: Text(
                'Atelier de parcours · Version ${step.workshopVersion}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final bloc = context.read<EventDetailsBloc>();
                final published = await openWorkshop(
                  context,
                  widget.eventDetails.event.id,
                  step.id,
                );
                if (published && context.mounted && !bloc.isClosed) {
                  bloc.add(LoadEventDetails());
                }
              },
            ),
          ..._personalRecording(context, scheme),
        ],
      ),
    );
  }

  List<Widget> _personalRecording(BuildContext context, ColorScheme scheme) {
    final record = widget.stepJourney;
    final journey = record?.journey;
    if (journey != null) {
      return [
        Divider(height: 1, color: scheme.onPrimary.withValues(alpha: .1)),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          title: const Text('Mon trajet · Bilan moto'),
          subtitle: Text(
            '${journey.distanceLabel}  ·  ${journey.totalTimeLabel}',
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: scheme.secondary),
          onTap: () => UserJourneyModal(
            journey: journey,
            isCurrentEvent: true,
            stepId: step.id,
          ).show(context),
        ),
      ];
    }
    if (record?.hasRecordedPositions != true) return [];
    // The top status already offers the same action for the live recording.
    if (widget.eventDetails.canFinishRecording &&
        widget.eventDetails.currentStepId == step.id) {
      return [];
    }
    return [
      FilledButton.tonal(
        onPressed: () async {
          final confirm = await showGlassConfirmationDialog(
            context: context,
            title: 'Terminer mon trajet',
            message: 'Finaliser votre trajet pour l’étape ${widget.number} ?',
            cancelLabel: 'Annuler',
            confirmLabel: 'Terminer',
          );
          if (confirm == true && context.mounted) {
            if (await finishJournal(
                  context,
                  widget.eventDetails.event.id,
                  step.id,
                ) ||
                !context.mounted) {
              return;
            }
            context.read<EventDetailsBloc>().add(
              TerminateUserJourney(stepId: step.id),
            );
          }
        },
        child: const Text('Terminer mon trajet', textAlign: TextAlign.center),
      ),
    ];
  }
}
