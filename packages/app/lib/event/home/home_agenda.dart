import 'dart:async';

import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/event/polls/poll_page.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/offline/library.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/widgets/route_weather_screen.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_router.gr.dart';
import '../bloc/events_bloc/user_events_bloc.dart';
import '../screens/event_details_screen.dart';
import '../services/event/event_repository.dart';
import '../types/event_details.dart';
import '../types/event_summary.dart';
import '../types/minimal_event.dart';
import 'departure_weather.dart';
import 'home_card.dart';
import 'home_plan.dart';

/// Keep the same actions when the agenda is empty or the network is down.
/// An active solo ride already has its own persistent resume bar.
Widget? agendaActions(BuildContext context, {required bool club}) {
  final session = context.select(
    (AuthBloc auth) => auth.state.authSession?.key,
  );
  final solo = context.select<OfflineLibrary?, bool>(
    (l) => session != null && l?.session == session && l!.personal == null,
  );
  final polls = club && session != null && context.read<DioClient?>() != null;
  if (!polls && !solo) return null;
  return RideActions(
    children: [if (polls) const PollEntry(), if (solo) const SoloEntry()],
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
    final boundary = widget.events.any(
      (e) => [
        e.startDate,
        HomePlan.endOf(e),
      ].any((date) => date.isAfter(last) && !date.isAfter(local)),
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
      for (final at in [e.startDate, HomePlan.endOf(e)]) {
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

    if (plan == null) {
      return widget.builder(shortcuts(), widget.events);
    }
    final account = context.select((AuthBloc b) => b.state.authSession?.key);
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
  final _client = http.Client();
  EventDetails? _details;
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
    _client.close();
    super.dispose();
  }

  Future<void> _load() async {
    final event = widget.plan.event;
    final phase = widget.plan.phase;
    if (event == null || phase == HomePhase.discover) return;
    final version = ++_version;
    final api = context.read<EventRepository>().eventApi;
    // The basic card remains navigable if route, summary or weather is offline.
    try {
      if (phase == HomePhase.memories) {
        final result = await api.getSummary(event.id);
        if (mounted && version == _version) setState(() => _summary = result);
        return;
      }
      final details = await api.getEventDetails(event.id);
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
      if (start == null ||
          event.startDate.difference(widget.now) > const Duration(days: 14)) {
        return;
      }
      final result = await DepartureWeather.fetch(
        _client,
        start,
        event.startDate,
      );
      if (mounted && version == _version) setState(() => _forecast = result);
    } catch (_) {
      // A failure of this optional enrichment must not replace the list.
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
        case HomeAction.film:
          RideFilmLink.open(context, event.id);
        case HomeAction.directions:
          final start = RouteWeather.stages(_details!).first.start;
          if (start != null) await _directions(context, start);
        case HomeAction.weather:
          final details = _details!;
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RouteWeatherScreen(details: details),
            ),
          );
        default:
          final landing = switch (action) {
            HomeAction.ride => EventLanding.ride,
            HomeAction.photos => EventLanding.addPhotos,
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

enum _DirectionsAction { maps, waze, copy }

Future<void> _directions(BuildContext context, Position start) async {
  final target = '${start.latitude},${start.longitude}';
  final place = [start.placeName, start.cityName].nonNulls
      .map((v) => v.trim())
      .where((v) => v.isNotEmpty)
      .toSet()
      .join(' · ');
  final selected = await showRideSheet<_DirectionsAction>(
    context: context,
    builder: (sheet) => ListView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: [
        RideSheetHeader(
          title: 'Rejoindre le départ',
          icon: Icons.flag_rounded,
          subtitle: place.isEmpty ? null : place,
        ),
        for (final (action, label, icon) in const [
          (_DirectionsAction.maps, 'Google Maps', Icons.directions_outlined),
          (_DirectionsAction.waze, 'Waze', Icons.navigation_outlined),
        ])
          RideSheetOption(
            icon: icon,
            title: label,
            trailing: Icon(
              Icons.open_in_new_rounded,
              color: Theme.of(sheet).colorScheme.onPrimaryContainer,
              size: 18,
            ),
            onTap: () => Navigator.pop(sheet, action),
          ),
        RideSheetOption(
          icon: Icons.copy_rounded,
          title: 'Copier les coordonnées',
          subtitle: target,
          onTap: () => Navigator.pop(sheet, _DirectionsAction.copy),
        ),
      ],
    ),
  );
  if (selected == null || !context.mounted) return;
  String message;
  try {
    if (selected == _DirectionsAction.copy) {
      await Clipboard.setData(ClipboardData(text: target));
      message = 'Coordonnées copiées';
    } else {
      final uri = selected == _DirectionsAction.waze
          ? Uri.https('www.waze.com', '/ul', {'ll': target, 'navigate': 'yes'})
          : Uri.https('www.google.com', '/maps/dir/', {
              'api': '1',
              'destination': target,
              'travelmode': 'driving',
            });
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      message = 'Impossible d’ouvrir l’itinéraire.';
    }
  } catch (_) {
    message = 'Action indisponible sur cet appareil.';
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
