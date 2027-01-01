import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_state.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/waitlist/management.dart';
import 'package:hollybike/event/waitlist/waitlist.dart';
import 'package:hollybike/event/widgets/event_form/event_form_modal.dart';
import 'package:hollybike/event/widgets/expenses/edit_budget_modal.dart';
import 'package:hollybike/event/widgets/journey/journey_import_modal_from_type.dart';
import 'package:hollybike/event/widgets/journey/timeline/timeline_step_actions_menu.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_menu.dart';
import 'package:hollybike/journey/service/journey_repository.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/utils/dates.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

bool _canReview(EventDetails? details) =>
    details != null &&
    details.isOrganizer &&
    (details.event.status == EventStatusState.pending ||
        details.event.status == EventStatusState.canceled);

Future<void> confirmPublication(BuildContext context) async {
  final bloc = context.read<EventDetailsBloc>();
  final initial = bloc.state.eventDetails;
  if (initial == null || !_canReview(initial)) return;
  final auth = context.read<AuthBloc?>();
  final session = auth?.state.authSession?.key;
  final client = context.read<DioClient?>();
  final event = initial.event;
  final limits =
      client != null &&
          session != null &&
          event.status == EventStatusState.pending
      ? WaitlistApi(client, session, event.id).call
      : null;

  final confirmed = await showRideSheet<bool>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: bloc,
      child: _PublicationReview(limits: limits),
    ),
  );
  if (confirmed != true ||
      !context.mounted ||
      bloc.isClosed ||
      auth?.state.authSession?.key != session) {
    return;
  }
  final current = bloc.state.eventDetails;
  if (_canReview(current) &&
      current!.event.id == event.id &&
      current.event.status == event.status &&
      current.event.startDate.isAfter(DateTime.now()) &&
      bloc.state is! EventOperationInProgress) {
    bloc.add(PublishEvent());
  }
}

class _PublicationReview extends StatefulWidget {
  final WaitRequest? limits;
  const _PublicationReview({required this.limits});

  @override
  State<_PublicationReview> createState() => _PublicationReviewState();
}

class _PublicationReviewState extends State<_PublicationReview> {
  late Future<WaitStatus>? _capacity = widget.limits?.call();
  bool _saving = false;
  String? _error;

  Future<void> _places(WaitStatus? limits) async {
    final request = widget.limits;
    if (request == null) return;
    if (limits != null && limits.manager) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => WaitManager(initial: limits, request: request),
        ),
      );
    }
    if (mounted) {
      setState(() {
        _capacity = request();
      });
    }
  }

  Future<void> _saveBudget(int? amount) async {
    final details = context.read<EventDetailsBloc>().state.eventDetails;
    if (details == null || !_canReview(details) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<EventRepository>().editBudget(
        details.event.id,
        amount,
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'Budget non enregistré. Réessayez.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<EventDetailsBloc>().state;
    final details = state.eventDetails;
    if (details == null || !_canReview(details)) {
      return const RideSheetHeader(title: 'Publication indisponible');
    }
    final event = details.event;
    final restore = event.status == EventStatusState.canceled;
    final past = !event.startDate.isAfter(DateTime.now());
    final busy = _saving || state is EventOperationInProgress;
    final steps = [...details.journeySteps]
      ..sort((a, b) => a.position.compareTo(b.position));
    final start = steps.firstOrNull?.journey.start;
    final location = start?.placeName ?? start?.cityName;
    final theme = Theme.of(context);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RideSheetHeader(
            title: restore ? 'Republier la sortie ?' : 'Publier la sortie ?',
            subtitle: event.name,
            icon: Icons.event_available_rounded,
          ),
          if (busy) const LinearProgressIndicator(),
          if (past || _error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  past
                      ? 'Modifiez la date de départ avant de publier cette sortie.'
                      : _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
          RideSheetOption(
            title: 'Rendez-vous',
            icon: Icons.schedule_rounded,
            subtitle: [
              'Départ ${formatReadableDate(event.startDate)}',
              if (event.endDate != null)
                'Fin ${formatReadableDate(event.endDate!)}'
              else
                'Fin prévue ${formatReadableDate(event.startDate.add(const Duration(hours: 4)))} · 4 h par défaut',
              if (location != null) 'Départ du parcours · $location',
              if (event.description?.trim().isNotEmpty == true)
                event.description!,
            ].join('\n'),
            onTap: busy ? null : () => EventFormModal.edit(context, event),
          ),
          FutureBuilder<WaitStatus>(
            future: _capacity,
            builder: (_, snapshot) {
              final data = snapshot.data;
              final loading =
                  snapshot.connectionState == ConnectionState.waiting;
              final limits = [
                if (data?.people != null) '${data!.people} personnes',
                if (data?.bikes != null) '${data!.bikes} motos',
              ];
              return RideSheetOption(
                title: 'Places',
                icon: Icons.groups_outlined,
                subtitle: switch (data) {
                  _ when restore => 'Modifiables après la republication',
                  _ when loading => 'Vérification des limites…',
                  _ when widget.limits == null => 'Limites indisponibles',
                  null => 'Limites indisponibles · Réessayer',
                  _ => limits.isEmpty ? 'Sans limite' : limits.join(' · '),
                },
                onTap:
                    busy ||
                        loading ||
                        widget.limits == null ||
                        data?.manager == false
                    ? null
                    : () => _places(data),
              );
            },
          ),
          RideSheetOption(
            title: 'Parcours',
            icon: Icons.route_rounded,
            subtitle: steps.isEmpty
                ? 'Aucun itinéraire'
                : '${steps.length} étape${steps.length == 1 ? '' : 's'}',
            onTap: busy || !details.canEditJourney
                ? null
                : () => _editSteps(context),
          ),
          RideSheetOption(
            title: 'Budget',
            icon: Icons.savings_outlined,
            subtitle: event.budget == null
                ? 'Non renseigné'
                : formatEventMoney(event.budget!),
            onTap: busy
                ? null
                : () => showRideSheet<void>(
                    context: context,
                    builder: (_) => EditBudgetModal(
                      budget: event.budget,
                      addMode: event.budget == null,
                      onBudgetChange: _saveBudget,
                      onRemove: event.budget == null
                          ? null
                          : () => _saveBudget(null),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              restore
                  ? 'Les inscriptions seront conservées et les participants prévenus.'
                  : 'Les places, le parcours et le budget peuvent être précisés après la publication.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          FilledButton(
            onPressed: busy || past
                ? null
                : () {
                    if (!event.startDate.isAfter(DateTime.now())) {
                      setState(() {});
                      return;
                    }
                    Navigator.pop(context, true);
                  },
            child: Text(restore ? 'Republier' : 'Publier'),
          ),
        ],
      ),
    );
  }
}

Future<void> _editSteps(BuildContext context) {
  final bloc = context.read<EventDetailsBloc>();
  return showRideSheet<void>(
    context: context,
    builder: (_) => BlocProvider(
      create: (context) => EventJourneyBloc(
        journeyRepository: context.read<JourneyRepository>(),
        eventRepository: context.read<EventRepository>(),
      ),
      child: BlocBuilder<EventDetailsBloc, EventDetailsState>(
        bloc: bloc,
        builder: (context, state) {
          final details = state.eventDetails;
          if (details == null ||
              !details.canEditJourney ||
              !_canReview(details)) {
            return const RideSheetHeader(title: 'Modification indisponible');
          }
          final steps = [...details.journeySteps]
            ..sort((a, b) => a.position.compareTo(b.position));
          return BlocBuilder<EventJourneyBloc, EventJourneyState>(
            builder: (context, journey) {
              final busy = journey.status == EventJourneyStatus.loading;
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RideSheetHeader(
                      title: 'Parcours',
                      subtitle: details.event.name,
                      icon: Icons.route_rounded,
                    ),
                    if (busy) const LinearProgressIndicator(),
                    if (journey is EventJourneyOperationFailure)
                      Text(
                        journey.errorMessage,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    for (final (index, step) in steps.indexed)
                      RideSheetOption(
                        title: journeyStepLabel(step, index + 1),
                        subtitle: [
                          if (step.journey.totalDistance != null)
                            step.journey.distanceLabel,
                          ?step.journey.readablePartialLocation,
                          if (step.isCurrent) 'Étape active',
                        ].join(' · '),
                        onTap: null,
                        trailing: AbsorbPointer(
                          absorbing: busy,
                          child: TimelineStepActionsMenu(
                            label: journeyStepLabel(step, index + 1),
                            step: step,
                            eventDetails: details,
                          ),
                        ),
                      ),
                    RideSheetOption(
                      title: 'Ajouter une étape',
                      icon: Icons.add_rounded,
                      onTap: busy
                          ? null
                          : () async {
                              final type = await showUploadJourneyMenu(
                                context,
                                eventName: details.event.name,
                              );
                              if (type != null && context.mounted) {
                                journeyImportModalFromType(
                                  context,
                                  type,
                                  details.event,
                                );
                              }
                            },
                    ),
                    FilledButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: const Text(
                        'Retour au récapitulatif',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
