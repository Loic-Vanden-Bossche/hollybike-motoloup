import 'package:hollybike/event/practice/step_practice.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/journey/navigation/departure_access.dart';
import 'package:hollybike/journey/navigation/directions.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/device_trial.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/maintenance/departure_maintenance.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/types/weather_trip.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../member/pairs.dart';
import '../trip/trip.dart';
import '../trip/trip_page.dart';
import '../types/event_details.dart';
import '../types/event_status_state.dart';
import '../types/minimal_event.dart';
import 'departure_weather.dart';

typedef DepartureTarget = ({bool map, int? step});

/// Keep the request that was already started by the home card. The local
/// copy and the event itself remain reachable if the request fails.
Future<DepartureTarget?> showDeparture(
  BuildContext context,
  MinimalEvent event,
  Future<EventDetails> request, {
  EventDetails? details,
  DepartureWeather? forecast,
}) {
  final session = context.read<AuthBloc>().state.authSession?.key;
  final library = context.read<OfflineLibrary?>();
  return showRideSheet<DepartureTarget>(
    context: context,
    builder: (sheet) {
      void close({bool map = false, int? step}) =>
          Navigator.pop(sheet, (map: map, step: step));
      return BlocListener<AuthBloc, AuthState>(
        listenWhen: (_, state) => state.authSession?.key != session,
        listener: (_, _) {
          final route = ModalRoute.of(sheet);
          if (route?.isActive != true) return;
          final nav = Navigator.of(sheet);
          nav.popUntil((r) => r == route);
          if (route!.isCurrent) nav.pop();
        },
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              RideSheetHeader(
                title: 'Avant le départ',
                subtitle: event.name,
                icon: Icons.checklist_rounded,
              ),
              FutureBuilder<EventDetails>(
                future: request,
                initialData: details,
                builder: (_, state) {
                  final offline =
                      state.hasError &&
                      library != null &&
                      !library.closed &&
                      library.session == session &&
                      (library.packs.containsKey(event.id) ||
                          library.dayPacks.keys.any(
                            (key) => key.$1 == event.id,
                          ));
                  final data = state.data;
                  if (data != null &&
                      data.event.id == event.id &&
                      data.isParticipating &&
                      data.event.status == EventStatusState.scheduled) {
                    return DeparturePanel(
                      details: data,
                      forecast: forecast,
                      onItinerary: () => close(
                        map: true,
                        step:
                            data.currentStepId ??
                            data.journeySteps
                                .where((step) => step.isCurrent)
                                .firstOrNull
                                ?.id,
                      ),
                      onMap: (step) => close(map: true, step: step),
                      onArrival: close,
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Text(
                        _date(event.startDate),
                        style: Theme.of(sheet).textTheme.titleMedium,
                      ),
                      if (state.connectionState == ConnectionState.waiting)
                        const LinearProgressIndicator()
                      else if (state.hasError)
                        Text(
                          offline
                              ? 'Détails indisponibles. Ouvrez la copie hors connexion.'
                              : 'Détails indisponibles. Vérifiez votre connexion.',
                        )
                      else
                        const Text(
                          'La sortie ou votre inscription a changé. Consultez la fiche.',
                        ),
                      if (offline)
                        RideActions(children: [OfflineLink(event: event.id)]),
                    ],
                  );
                },
              ),
              TextButton.icon(
                onPressed: close,
                icon: const Icon(Icons.event_outlined),
                label: const Text('Voir la sortie'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _date(DateTime date) =>
    DateFormat('EEE d MMM · HH:mm', 'fr_FR').format(date.toLocal());

/// The same checklist is used on the event page and from the home shortcut.
class DeparturePanel extends StatefulWidget {
  final EventDetails details;
  final ValueChanged<int> onMap;
  final VoidCallback onArrival;
  final VoidCallback? onItinerary;
  final DepartureWeather? forecast;
  const DeparturePanel({
    super.key,
    required this.details,
    required this.onMap,
    required this.onArrival,
    this.onItinerary,
    this.forecast,
  });

  @override
  State<DeparturePanel> createState() => _DeparturePanelState();
}

class _DeparturePanelState extends State<DeparturePanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final event = details.event;
    final scheduled = event.status == EventStatusState.scheduled;
    final session = context.select((AuthBloc? b) => b?.state.authSession?.key);
    final library = context.select<OfflineLibrary?, bool>(
      (l) => session != null && l?.session == session && !l!.closed,
    );
    final step =
        details.journeySteps
            .where((s) => s.id == details.currentStepId || s.isCurrent)
            .firstOrNull ??
        details.journeySteps.firstOrNull;
    final file = step == null
        ? details.currentJourney?.file
        : step.journey.file;
    final activity = step?.activity ?? details.activity;
    final cycling = activity != 'moto';
    final fuel =
        !cycling &&
        scheduled &&
        RideMap.supported &&
        file != null &&
        file.isNotEmpty;
    final bike =
        !cycling &&
        scheduled &&
        session != null &&
        context.read<DioClient?>() != null;
    final trip = library && multiDay(event);
    final stages = RouteWeather.stages(details);
    final start = stages.firstOrNull?.start;
    final destination = start == null ? null : RideDestination.start(start);
    final weather = WeatherTrip(details);
    final forecast = widget.forecast;
    final showForecast =
        widget.onItinerary != null &&
        weather.visible &&
        !weather.early &&
        (weather.places.isNotEmpty || weather.route);
    final checks = [
      if (cycling) 'Vélo et ravitaillement',
      if (bike) 'Entretien',
      if (fuel) 'Carburant',
      if (trip) 'Programme',
      'Intercom',
    ];
    final children = [
      if (scheduled) ...[
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                spacing: 8,
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    color: Theme.of(context).colorScheme.secondary,
                    size: 19,
                  ),
                  Expanded(
                    child: Text(
                      _date(event.startDate),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              Text(
                destination?.name ?? 'Point de départ à préciser',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (destination != null)
                FilledButton.icon(
                  icon: const Icon(Icons.near_me_rounded),
                  label: const Text('Rejoindre le départ'),
                  onPressed: () => destination.open(
                    context,
                    activity: activity,
                    onArrival: widget.onArrival,
                  ),
                ),
            ],
          ),
        ),
        if (session != null &&
            details.isParticipating &&
            context.read<DioClient?>() != null)
          RideAction(
            icon: Icons.waving_hand_outlined,
            label: 'Accueil',
            detail: const Text('Première sortie ou bénévole'),
            onTap: () => WelcomePage.open(context, event.id, event.startDate),
          ),
        if (showForecast)
          RideAction(
            icon: Icons.cloud_outlined,
            label: 'Météo du départ',
            detail: Text(
              forecast == null
                  ? 'Consulter les prévisions'
                  : '${forecast.degrees} °C · ${forecast.label}',
            ),
            onTap: () => WeatherForecastCard.open(context, details),
          ),
        if (widget.onItinerary != null &&
            stages.any((ride) => ride.file?.isNotEmpty == true))
          RideAction(
            icon: Icons.map_outlined,
            label: 'Voir l’itinéraire',
            onTap: widget.onItinerary!,
          ),
      ],
      if (library && (scheduled || event.status == EventStatusState.now))
        OfflineLink(event: event.id, details: details),
      if (library && scheduled)
        RideAction(
          icon: Icons.battery_saver_outlined,
          label: "Autonomie du téléphone",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DeviceTrial(
                library: context.read<OfflineLibrary?>()!,
                event: event.id,
              ),
            ),
          ),
        ),
      if (scheduled)
        Semantics(
          expanded: _expanded,
          child: RideAction(
            icon: Icons.checklist_rounded,
            label: 'Points à vérifier',
            detail: Text(checks.join(' · ')),
            trailing: Icon(
              _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            onTap: () => setState(() => _expanded = !_expanded),
          ),
        ),
      if (_expanded || !scheduled) ...[
        if (cycling &&
            session != null &&
            (scheduled || event.status == EventStatusState.now))
          CycleDeparture(
            event.id,
            session,
            activity,
            step?.journey ?? details.currentJourney,
            key: ValueKey((session, event.id, activity)),
          ),
        if (bike) DepartureMaintenance(details: details),
        if (fuel)
          RideAction(
            icon: Icons.local_gas_station_outlined,
            label: 'Prévoir le plein',
            detail: Text(
              step != null && details.journeySteps.length > 1
                  ? 'Stations · ${step.name ?? 'Étape ${step.position}'}'
                  : 'Stations et détours sur le trajet',
            ),
            onTap: () => FuelButton.open(
              context,
              along: true,
              fileUrl: file,
              title: step?.name ?? event.name,
            ),
          ),
        if (trip) TripLink(details: details, onMap: widget.onMap),
        if (scheduled) const DepartureAudioCheck(),
      ],
    ];
    if (children.isEmpty) return const SizedBox.shrink();
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: RideActions(children: children),
    );
  }
}
