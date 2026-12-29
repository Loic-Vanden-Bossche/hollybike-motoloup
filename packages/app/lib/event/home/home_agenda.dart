import 'dart:async';

import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/club_studio.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/event/polls/poll_page.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/positions/background/tracking_nav_intent.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/journey/navigation/directions.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';
import 'package:hollybike/weather/services/weather_forecast_api.dart';
import 'package:hollybike/weather/types/weather_trip.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_router.gr.dart';
import '../bloc/events_bloc/user_events_bloc.dart';
import '../screens/event_details_screen.dart';
import '../member/calendar.dart';
import '../member/selection.dart';
import '../services/event/event_repository.dart';
import '../types/event_details.dart';
import '../types/event_summary.dart';
import '../types/minimal_event.dart';
import 'departure.dart';
import 'departure_weather.dart';
import 'home_card.dart';
import 'home_plan.dart';

/// Journals belong to a verified account, including when the club is offline.
/// Select the destination only, so recorded GPS points don't rebuild the list.
Widget? _recordingAction(BuildContext context, {required bool showSaved}) {
  final session = context.select((AuthBloc b) => b.state.authSession?.key);
  final sharing = context.select(
    (MyPositionBloc b) => b.state.isRunning ? b.state.eventId : null,
  );
  final target = context.select((OfflineLibrary? library) {
    if (session == null ||
        library == null ||
        library.session != session ||
        library.closed ||
        !library.ready) {
      return null;
    }
    final shared = sharing == null ? null : library.sharedDraft(sharing);
    final log = shared ?? library.active ?? library.pausedClub;
    final ride = library.personal;
    if (ride != null && (log == null || log == ride.journal)) {
      return (library: library, ride: ride, log: ride.journal, sync: false);
    }
    final journal = log ?? library.recordings.firstOrNull;
    final recent = showSaved && journal == null
        ? library.soloRides.where((r) => r.saved).firstOrNull
        : null;
    // Recording is mutable. A pause can become a pending upload without
    // changing the identity of the journal selected above.
    return (
      library: library,
      ride: recent,
      log: journal,
      sync: journal?.pending == true,
    );
  });
  if (target == null) return null;
  final (:library, :ride, :log, :sync) = target;
  if (log == null &&
      (ride == null ||
          DateTime.now().difference(ride.date) >= const Duration(days: 7))) {
    return null;
  }
  return RideActions(
    children: [
      RideAction(
        icon: sync
            ? Icons.sync
            : log == null
            ? Icons.route
            : Icons.gps_fixed,
        label: sync
            ? 'Finaliser l’enregistrement'
            : log == null
            ? 'Voir mon bilan'
            : 'Reprendre le GPS',
        detail: Text(ride?.name ?? log!.name),
        onTap: () {
          if (library.closed ||
              context.read<AuthBloc>().state.authSession?.key != session) {
            return;
          }
          if (ride != null) {
            openPersonal(context, ride: ride);
          } else if (log != null && library.recordings.contains(log)) {
            if (log.event == sharing && log == library.sharedDraft(log.event)) {
              TrackingNavIntent.resume(log.event);
            } else {
              openOffline(context, library, log.event);
            }
          }
        },
      ),
    ],
  );
}

/// Keep the same actions when the agenda is empty or the network is down.
Widget? agendaActions(
  BuildContext context, {
  required bool club,
  bool offline = false,
}) {
  if (offline && !club) {
    final recording = _recordingAction(context, showSaved: true);
    if (recording != null) return recording;
  }
  final session = context.select(
    (AuthBloc auth) => auth.state.authSession?.key,
  );
  final solo = context.select<OfflineLibrary?, bool>(
    (l) =>
        session != null &&
        l?.session == session &&
        l!.personal == null &&
        l.active == null,
  );
  final online = session != null && context.read<DioClient?>() != null;
  final meetup = ClubScope.of(context)?.meetup ?? '';
  final showMeetup = session != null && meetup.isNotEmpty;
  if (!online && !solo && !showMeetup) return null;
  return RideActions(
    children: [
      if (showMeetup)
        RideAction(
          icon: Icons.location_on_outlined,
          label: meetup,
          onTap: () => ClubStudio.open(context),
        ),
      if (online && club) const PollEntry(),
      if (online && club)
        RideAction(
          icon: Icons.tune_rounded,
          label: 'Filtres de sorties',
          onTap: () => SelectionPage.open(context),
        ),
      if (online && !club)
        RideAction(
          icon: Icons.event_repeat_rounded,
          label: 'Mes inscriptions',
          detail: const Text('Synchroniser mon agenda'),
          onTap: () => SubscriptionPage.open(context),
        ),
      if (solo) const SoloEntry(),
    ],
  );
}

class HomeAgenda extends StatefulWidget {
  final List<MinimalEvent> events;
  final bool personal;
  final VoidCallback? explore;
  final VoidCallback refresh;
  final Widget Function(Widget? header, List<MinimalEvent> rest) builder;
  const HomeAgenda({
    super.key,
    required this.events,
    required this.personal,
    required this.explore,
    required this.refresh,
    required this.builder,
  });

  @override
  State<HomeAgenda> createState() => _HomeAgendaState();
}

class _HomeAgendaState extends State<HomeAgenda> with WidgetsBindingObserver {
  DateTime _now = DateTime.now();
  Timer? _timer;
  bool _foreground = true;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (_visible == visible) return;
    _visible = visible;
    _updateClock();
  }

  @override
  void didUpdateWidget(HomeAgenda oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.events, oldWidget.events)) _updateClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updateClock();
  }

  void _updateClock() {
    _timer?.cancel();
    if (!_visible || !_foreground) return;
    final last = _now;
    final local = DateTime.now();
    final stale = local.difference(last) > const Duration(minutes: 5);
    List<DateTime> boundaries(MinimalEvent e) => [
      e.startDate,
      HomePlan.endOf(e),
      ?HomePlan.offerEnd(e),
    ];
    final boundary = widget.events.any(
      (e) =>
          boundaries(e)
              .any((date) => date.isAfter(last) && !date.isAfter(local)),
    );
    setState(() => _now = local);
    if (stale || boundary) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _visible) widget.refresh();
      });
    }
    // Also wake on a non-round start or finish (including a manual time).
    var delay = Duration(
      milliseconds: 60000 - local.second * 1000 - local.millisecond,
    );
    for (final e in widget.events) {
      for (final at in boundaries(e)) {
        final remaining = at.difference(local);
        if (remaining > Duration.zero && remaining < delay) delay = remaining;
      }
    }
    _timer = Timer(delay, _updateClock);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tracking = context.select(
      (MyPositionBloc b) => b.state.isRunning ? b.state.eventId : null,
    );
    final memberships = context.select(
      (UserEventsBloc bloc) => bloc.state.events,
    );
    final personal = HomePlan.personal(
      widget.personal ? widget.events : memberships,
      _now,
      tracking: tracking,
    );
    final plan = widget.personal
        ? personal
        : personal.phase == HomePhase.explore
        ? HomePlan.discover(widget.events, _now)
        : null;
    final actions = agendaActions(context, club: !widget.personal);
    Widget? shortcuts([Widget? spotlight]) {
      final entries = [?spotlight, ?actions];
      if (entries.length <= 1) return entries.firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: entries,
      );
    }

    final account = context.select((AuthBloc b) => b.state.authSession?.key);
    if (widget.personal) {
      final idle = personal.phase == HomePhase.explore;
      final recording = _recordingAction(context, showSaved: idle);
      if (recording != null) {
        return widget.builder(shortcuts(recording), widget.events);
      }
      final history = context.select(
        (OfflineLibrary? l) =>
            l != null &&
            l.session == account &&
            (l.soloRides.isNotEmpty || l.completed.isNotEmpty),
      );
      if (idle && actions != null && (widget.events.isNotEmpty || history)) {
        return widget.builder(actions, widget.events);
      }
    }
    if (plan == null) {
      return widget.builder(shortcuts(), widget.events);
    }
    final header = _Spotlight(
      key: ValueKey((account, plan.phase, plan.event?.id)),
      now: _now,
      plan: plan,
      explore: widget.explore,
    );
    return widget.builder(
      shortcuts(header),
      widget.events.where((e) => e.id != plan.event?.id).toList(),
    );
  }
}

class _Spotlight extends StatefulWidget {
  final HomePlan plan;
  final DateTime now;
  final VoidCallback? explore;
  const _Spotlight({
    super.key,
    required this.plan,
    required this.now,
    required this.explore,
  });
  @override
  State<_Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<_Spotlight> {
  final _weather = WeatherForecastApi();
  EventDetails? _details;
  Future<EventDetails>? _request;
  EventSummary? _summary;
  DepartureWeather? _forecast;
  int _version = 0;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_Spotlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan.event?.startDate != widget.plan.event?.startDate ||
        oldWidget.plan.event?.updatedAt != widget.plan.event?.updatedAt) {
      _details = null;
      _summary = null;
      _forecast = null;
    }
    if (!identical(oldWidget.plan.event, widget.plan.event) ||
        oldWidget.now.hour != widget.now.hour) {
      _load();
    }
  }

  @override
  void dispose() {
    _version++;
    super.dispose();
  }

  Future<void> _load() async {
    final event = widget.plan.event;
    final phase = widget.plan.phase;
    if (event == null ||
        phase == HomePhase.discover ||
        phase == HomePhase.waiting ||
        phase == HomePhase.offered) {
      return;
    }
    final version = ++_version;
    final api = context.read<EventRepository>().eventApi;
    // The basic card remains navigable if route, summary or weather is offline.
    try {
      if (phase == HomePhase.memories) {
        final result = await api.getSummary(event.id);
        if (mounted && version == _version) setState(() => _summary = result);
        return;
      }
      final details = await (_request = api.getEventDetails(event.id));
      if (!mounted || version != _version) return;
      if (details.event.id != event.id || !details.isParticipating) {
        setState(() {
          _details = null;
          _forecast = null;
        });
        return;
      }
      final start = RouteWeather.stages(details).firstOrNull?.start;
      final previous = _details;
      setState(() {
        if (previous == null ||
            RouteWeather.stages(previous).firstOrNull?.start != start) {
          _forecast = null;
        }
        _details = details;
      });
      if (phase == HomePhase.ride) return;
      if (start == null || WeatherTrip(details, clock: widget.now).early) {
        return;
      }
      final result = await DepartureWeather.fetch(
        _weather,
        start,
        event.startDate,
        event.endDate,
      );
      if (mounted && version == _version) setState(() => _forecast = result);
    } catch (_) {
      // A tap after a failed load can try again, even before the next refresh.
      if (mounted && version == _version && _details == null) _request = null;
    }
  }

  Future<void> _open(HomeAction action) async {
    if (_opening) return;
    _opening = true;
    try {
      if (action == HomeAction.explore) {
        widget.explore?.call();
        return;
      }
      final event = widget.plan.event!;
      switch (action) {
        case HomeAction.prepare:
          if (_request == null) unawaited(_load());
          final request = _request;
          if (request == null) return;
          final target = await showDeparture(
            context,
            event,
            request,
            details: _details,
            forecast: _forecast,
          );
          if (target == null || !mounted) return;
          await context.router.push(
            EventDetailsRoute(
              event: event,
              animate: false,
              initialStepId: target.step,
              landing: target.map ? EventLanding.map : EventLanding.info,
            ),
          );
          if (mounted) unawaited(_load());
        case HomeAction.film:
          RideFilmLink.open(context, event.id);
        case HomeAction.directions:
          final current = _details;
          if (current == null) return;
          final start = RouteWeather.stages(current).firstOrNull?.start;
          if (start != null) {
            await RideDestination.start(start).open(
              context,
              activity:
                  current.journeySteps.firstOrNull?.activity ??
                  current.activity,
              onArrival: () {
                context.router.push(
                  EventDetailsRoute(event: event, animate: false),
                );
              },
            );
          }
        case HomeAction.weather:
          final current = _details;
          if (current != null) await WeatherForecastCard.open(context, current);
        default:
          final landing = switch (action) {
            HomeAction.ride => EventLanding.ride,
            HomeAction.registration => EventLanding.registration,
            HomeAction.map => EventLanding.map,
            _ => EventLanding.info,
          };
          await context.router.push(
            EventDetailsRoute(event: event, animate: false, landing: landing),
          );
          if (mounted) unawaited(_load());
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => HomeCard(
    plan: widget.plan,
    now: widget.now,
    details: _details,
    forecast: _forecast,
    summary: _summary,
    supportsMap: RideMap.supported,
    onAction: _open,
  );
}
