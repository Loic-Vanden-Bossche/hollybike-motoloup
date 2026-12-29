import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/navigation/directions.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';
import 'package:intl/intl.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';

import '../home/departure_weather.dart';
import '../home/home_landscape.dart';
import '../types/event_details.dart';
import '../types/event_status_state.dart';
import '../types/event_summary.dart';
import 'agenda.dart';
import 'day_editor.dart';
import 'trip.dart';
import 'grand/grand_trip.dart';
import 'voyage_tools.dart';

class TripLink extends StatelessWidget {
  final EventDetails details;
  final ValueChanged<int> onMap;
  const TripLink({super.key, required this.details, required this.onMap});
  @override
  Widget build(BuildContext context) {
    return RideAction(
      icon: Icons.calendar_month_rounded,
      label: 'Voyage de ${dayCount(details.event)} jours',
      detail: const Text('Programme, réservations et budget'),
      onTap: () async {
        final lib = context.read<OfflineLibrary?>();
        if (lib == null) return;
        final nav = Navigator.of(context), origin = ModalRoute.of(context);
        final step = await nav.push<int>(
          MaterialPageRoute(
            builder: (_) => BlocListener<AuthBloc, AuthState>(
              listenWhen: (a, b) => a.authSession?.key != b.authSession?.key,
              listener: (_, state) =>
                  nav.popUntil((r) => r == origin || r.isFirst),
              child: TripPage(details: details, library: lib),
            ),
          ),
        );
        if (context.mounted && step != null && !lib.closed) onMap(step);
      },
    );
  }
}

class TripPage extends StatefulWidget {
  final EventDetails details;
  final OfflineLibrary library;
  final DateTime Function() clock;
  const TripPage({
    super.key,
    required this.details,
    required this.library,
    this.clock = DateTime.now,
  });
  @override
  State<TripPage> createState() => _TripPageState();
}

class _TripPageState extends State<TripPage> with WidgetsBindingObserver {
  EventDetails get details => widget.details;
  late Future<TripPlan> plan = _request();
  final _scroll = ScrollController(keepScrollOffset: false);
  Timer? _midnight;
  int? _today;
  bool _manual = false;
  int _focus = 0;
  String? expanded;
  Future<TripPlan> _request([Object? payload]) =>
      widget.library.tripFor(details, payload);

  void _refresh() {
    final request = _request();
    setState(() {
      plan = request;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updateDay();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _midnight?.cancel();
    if (state == AppLifecycleState.resumed) setState(_updateDay);
  }

  void _updateDay() {
    final now = widget.clock().toLocal();
    _today = tripDayNumber(details.event, now);
    if (!_manual) {
      _focus = _today ?? 0;
      expanded = _today == null ? null : tripDate(now);
    }
    // A local calendar day can last 23 or 25 hours.
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight?.cancel();
    _midnight = Timer(next.difference(now), () => setState(_updateDay));
  }

  void _showToday() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _manual = false;
      _updateDay();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _edit(TripPlan current, String date) async {
    String? open;
    final result = await Navigator.push<TripPlan>(
      context,
      MaterialPageRoute(
        builder: (_) => DayEditor(
          plan: current,
          date: date,
          details: details,
          previewChange: (day) async {
            final board = await widget.library.api(
              '/events/${details.event.id}/voyage',
            );
            if (widget.library.closed ||
                board['self'] != details.callerParticipation?.userId) {
              throw StateError('Compte modifié');
            }
            return shiftedBookings(board, date, day);
          },
          save: (day) {
            open = day?.date;
            return _request({
              'revision': current.revision,
              'date': date,
              'day': day?.toJson(),
              if (day == null) 'confirmRemoval': true,
            });
          },
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() {
        _manual = true;
        expanded = open;
        if (open != null) {
          _focus = tripDayNumber(details.event, DateTime.parse(open!)) ?? 0;
        }
        plan = Future.value(result);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mon voyage'),
      actions: [
        if (_today != null)
          IconButton(
            tooltip: 'Revenir à aujourd’hui',
            onPressed: _showToday,
            icon: const Icon(Icons.today_rounded),
          ),
        IconButton(
          tooltip: 'Actualiser le programme',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<TripPlan>(
        future: plan,
        builder: (ctx, state) {
          if (state.hasError) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  spacing: 16,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 38),
                    const Text(
                      'Programme indisponible. Vérifiez votre inscription et votre connexion.',
                      textAlign: TextAlign.center,
                    ),
                    FilledButton(
                      onPressed: _refresh,
                      child: const Text('Réessayer'),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          openVoyageDocuments(context, details, expanded),
                      child: const Text('Mes documents'),
                    ),
                    OutlinedButton(
                      onPressed: () => openOffline(context, widget.library),
                      child: const Text('Mes téléchargements'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!state.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final current = state.requireData;
          final event = details.event;
          final count = dayCount(event);
          final from = tripDate(event.startDate), to = tripDate(event.endDate!);
          final previous = current.days
              .where(
                (d) => d.date.compareTo(from) < 0 || d.date.compareTo(to) > 0,
              )
              .toList();
          final last = count + previous.length;
          Widget item(int index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: _Summary(plan: current, details: details),
              );
            }
            final date = index > count
                ? previous[index - count - 1].date
                : tripDate(tripDateAt(event, index - 1));
            final entry = current.on(date);
            final edit = current.manager && details.canEditJourney;
            return Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, index == last ? 40 : 12),
              child: _DayCard(
                key: ValueKey(date),
                index: index,
                details: details,
                plan: current,
                library: widget.library,
                date: date,
                day: entry,
                today: index == _today,
                open: entry != null && date == expanded,
                toggle: () => setState(() {
                  _manual = true;
                  expanded = date == expanded ? null : date;
                  if (expanded != null) _focus = index;
                }),
                edit: edit ? () => _edit(current, date) : null,
              ),
            );
          }

          // Start at the selected day, even for long trips with variable
          // card heights. Earlier dates and the summary grow upwards.
          final focus = _focus <= last ? _focus : 0;
          const center = ValueKey('trip-days');
          return CustomScrollView(
            key: ValueKey(focus),
            controller: _scroll,
            center: center,
            anchor: focus == 0 ? 0 : .12,
            slivers: [
              if (focus > 0)
                SliverList.builder(
                  itemCount: focus,
                  itemBuilder: (_, i) => item(focus - i - 1),
                ),
              SliverList.builder(
                key: center,
                itemCount: last - focus + 1,
                itemBuilder: (_, i) => item(focus + i),
              ),
            ],
          );
        },
      ),
    ),
  );
}

String _distance(TripTotals totals) => totals.unknown == 0
    ? kilometers(totals.meters)
    : totals.meters == 0
    ? 'Distance inconnue'
    : '≥ ${kilometers(totals.meters)}';

class _Summary extends StatelessWidget {
  final TripPlan plan;
  final EventDetails details;
  const _Summary({required this.plan, required this.details});
  @override
  Widget build(BuildContext context) {
    final e = details.event;
    final theme = Theme.of(context), c = theme.colorScheme;
    final totals = TripTotals(plan, details);
    final missing = details.journeySteps.length - totals.assigned;
    final first = DateFormat('d MMM', 'fr_FR').format(e.startDate.toLocal());
    final last = DateFormat('d MMM yyyy', 'fr_FR').format(e.endDate!.toLocal());
    final pending = plan.days
        .expand((d) => d.bookings)
        .where((b) => !b.confirmed)
        .length;
    final amount = plan.budget;
    Widget line(String label, String value, {Color? color}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Expanded(flex: 3, child: Text(label)),
        Expanded(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Material(
          color: c.primaryContainer,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                alignment: Alignment.bottomLeft,
                children: [
                  Positioned.fill(
                    child: HomeLandscape(
                      now: e.startDate.toLocal(),
                      sky: Sky.clear,
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: .84),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 72, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 5,
                      children: [
                        Text(
                          '$first – $last',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          e.name,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Text(
                      e.status == EventStatusState.finished
                          ? 'Bilan du voyage'
                          : 'Vue d’ensemble',
                      style: theme.textTheme.titleMedium,
                    ),
                    line(
                      'Jours préparés',
                      '${plan.days.length} / ${dayCount(e)}',
                      color: c.secondary,
                    ),
                    if (totals.assigned > 0) ...[
                      line('Distance prévue', _distance(totals)),
                      if (e.status == EventStatusState.now ||
                          e.status == EventStatusState.finished ||
                          totals.completed > 0)
                        line(
                          'Mes étapes terminées',
                          '${totals.completed} / ${totals.assigned}',
                        ),
                    ],
                    if (plan.nights > 0)
                      line('Nuitées prévues', '${plan.nights}'),
                    if (pending > 0)
                      line(
                        'Réservations en attente',
                        '$pending',
                        color: c.tertiary,
                      ),
                    if (amount != null || totals.spent != null) ...[
                      const Divider(height: 1),
                      if (amount != null)
                        line('Budgets des journées', formatEventMoney(amount)),
                      if (e.budget != null)
                        line(
                          'Budget de la sortie',
                          formatEventMoney(e.budget!),
                        ),
                      if (totals.spent != null)
                        line(
                          'Dépenses de la sortie',
                          formatEventMoney(totals.spent!),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        FilledButton.icon(
          onPressed: () => openGrandTrip(context, details),
          icon: const Icon(Icons.route_outlined),
          label: const Text('Le grand voyage'),
        ),
        if (missing > 0)
          Text(
            '$missing étape${missing == 1 ? '' : 's'} à répartir dans le programme.',
            style: TextStyle(color: c.secondary),
          ),
        if (plan.days.isEmpty)
          Text(
            plan.manager && details.canEditJourney
                ? 'Choisissez une date pour lui associer des étapes, un budget et des réservations.'
                : 'L’organisation n’a pas encore renseigné le programme.',
          ),
      ],
    );
  }
}

Widget _reveal(Duration duration, Widget child) {
  if (duration == Duration.zero) return child;
  return AnimatedSize(
    alignment: Alignment.topCenter,
    duration: duration,
    curve: Curves.easeOutCubic,
    child: child,
  );
}

class _DayCard extends StatelessWidget {
  final EventDetails details;
  final TripPlan plan;
  final OfflineLibrary library;
  final TripDay? day;
  final int index;
  final String date;
  final bool today;
  final bool open;
  final VoidCallback toggle;
  final VoidCallback? edit;
  const _DayCard({
    super.key,
    required this.details,
    required this.plan,
    required this.library,
    required this.day,
    required this.index,
    required this.date,
    required this.today,
    required this.open,
    required this.toggle,
    this.edit,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final d = day;
    final valid = d?.within(details.event) ?? true;
    final totals = d == null ? null : TripTotals(plan, details, day: d);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return Material(
      color: c.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: open || today
              ? c.secondary.withValues(alpha: .55)
              : c.outlineVariant.withValues(alpha: .28),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: d == null ? edit : toggle,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                spacing: 12,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.secondary.withValues(alpha: .11),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Text(
                        valid ? 'J$index' : '!',
                        style: TextStyle(
                          color: valid ? c.secondary : c.error,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          '${today ? 'Aujourd’hui · ' : ''}${tripLabel(date)}',
                          style: TextStyle(
                            color: c.secondary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          d?.title ??
                              (edit != null
                                  ? 'Préparer la journée'
                                  : 'Programme à venir'),
                          style: theme.textTheme.titleMedium,
                        ),
                        if (d != null)
                          Text(
                            '${d.hours} · ${totals!.assigned == 0 ? 'Sans trajet' : _distance(totals)}',
                            style: theme.textTheme.bodyMedium,
                          ),
                        if (!valid)
                          Text(
                            'Hors des dates de la sortie',
                            style: TextStyle(color: c.error),
                          ),
                      ],
                    ),
                  ),
                  if (d != null)
                    AnimatedRotation(
                      duration: duration,
                      turns: open ? 0.5 : 0,
                      child: const Icon(Icons.expand_more),
                    )
                  else if (edit != null)
                    Icon(Icons.add, color: c.secondary),
                ],
              ),
            ),
          ),
          _reveal(
            duration,
            open && d != null
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        const Divider(height: 1),
                        _DayRoutes(
                          day: d,
                          details: details,
                          library: library,
                          today: today,
                        ),
                        if (valid)
                          FilledButton.tonalIcon(
                            onPressed: () =>
                                openGrandTrip(context, details, date: date),
                            icon: const Icon(Icons.event_available_outlined),
                            label: const Text('Ma journée et mes réservations'),
                          ),
                        if (d.bookings.isNotEmpty)
                          TripAgenda(day: d, plan: plan),
                        if (d.budget != null)
                          Text(
                            'Budget · ${formatEventMoney(d.budget!)}',
                            style: theme.textTheme.titleSmall,
                          ),
                        if (totals!.spent != null)
                          Text(
                            'Dépenses du jour · ${formatEventMoney(totals.spent!)}',
                          ),
                        if (valid &&
                            details.event.status != EventStatusState.finished &&
                            WeatherForecastCard.canShow(d.forDay(details)))
                          WeatherForecastCard(eventDetails: d.forDay(details)),
                        if (edit != null)
                          FilledButton.icon(
                            onPressed: edit,
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Modifier la journée'),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _DayRoutes extends StatelessWidget {
  final EventDetails details;
  final TripDay day;
  final OfflineLibrary library;
  final bool today;
  const _DayRoutes({
    required this.today,
    required this.day,
    required this.details,
    required this.library,
  });

  @override
  Widget build(BuildContext context) {
    final event = details.event;
    final active =
        day.within(event) &&
        (event.status == EventStatusState.now ||
            event.status == EventStatusState.scheduled);
    final steps = day.routes(details);
    final next = active && today ? day.nextStep(details) : null;
    final start = steps.firstOrNull?.journey.start;
    final meeting =
        start != null &&
            start.latitude.abs() <= 90 &&
            start.longitude.abs() <= 180
        ? RideDestination.start(start)
        : null;
    final time = tripClock(day.start);
    return RideActions(
      children: [
        if (next != null)
          RideAction(
            icon: Icons.route_rounded,
            label: 'Prochaine étape',
            detail: Text(
              [
                next.name ?? 'Étape ${next.position + 1}',
                if (next.journey.distanceLabel.isNotEmpty)
                  next.journey.distanceLabel,
              ].join(' · '),
            ),
            trailing: const Icon(Icons.map_outlined),
            onTap: () => Navigator.pop(context, next.id),
          ),
        if (active) ...[
          if (meeting != null)
            RideAction(
              icon: Icons.near_me_rounded,
              label: 'Rendez-vous · $time',
              detail: Text(meeting.name),
              onTap: () =>
                  meeting.open(context, activity: steps.first.activity),
            )
          else if (steps.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Rendez-vous · $time · Lieu à préciser'),
            ),
          ListenableBuilder(
            listenable: library,
            builder: (context, _) {
              final pack = library.copyOf(event.id, day.date);
              final busy =
                  library.downloading == event.id &&
                  library.downloadingDay == day.date;
              final stale =
                  pack != null &&
                  (library.outdatedTrip(pack) || pack.stale(details));
              return RideAction(
                icon: pack == null
                    ? Icons.download_outlined
                    : Icons.offline_pin_outlined,
                label: busy
                    ? library.task
                    : pack == null
                    ? 'Télécharger la journée'
                    : stale
                    ? 'Copie à actualiser'
                    : pack.complete
                    ? 'Voir hors connexion'
                    : 'Copie partielle',
                detail: busy
                    ? LinearProgressIndicator(value: library.progress)
                    : null,
                onTap: () => openOffline(context, library, event.id, day.date),
              );
            },
          ),
        ],
        for (final step in steps)
          if (step.id != next?.id)
            RideAction(
              icon: Icons.route_outlined,
              label: step.name ?? 'Étape ${step.position + 1}',
              detail: step.journey.totalDistance == null
                  ? null
                  : Text(step.journey.distanceLabel),
              trailing: const Icon(Icons.map_outlined),
              onTap: () => Navigator.pop(context, step.id),
            ),
      ],
    );
  }
}
