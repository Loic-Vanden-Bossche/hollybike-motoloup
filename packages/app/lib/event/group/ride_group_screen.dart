import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';

import '../widgets/details/event_details_scroll_wrapper.dart';
import 'board_page.dart';
import 'coordination.dart';
import 'coordination_page.dart';
import 'crew_tracker.dart';
import 'crew_watch.dart';
import 'crew_route.dart';
import 'crew_panel.dart';
import 'group_board.dart';
import 'group_finish.dart';
import 'group_sheets.dart';
import 'ride_group.dart';
import 'signal_sheet.dart';

class RideGroupLink extends StatelessWidget {
  final int eventId;
  final int self;
  final bool live;
  const RideGroupLink({
    super.key,
    required this.eventId,
    required this.self,
    required this.live,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.secondary.withValues(alpha: .09),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.secondary.withValues(alpha: .24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => RideGroupScreen.open(
          context,
          eventId,
          self,
          context.read<UserPositionsBloc>(),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            spacing: 12,
            children: [
              Icon(Icons.groups_rounded, color: c.secondary),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      live ? 'Suivre le groupe' : 'Préparer le groupe',
                      style: TextStyle(
                        color: c.secondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      live
                          ? 'Statuts et positions partagées'
                          : 'Rythmes, équipages et présences',
                      style: TextStyle(
                        color: c.onPrimaryContainer,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

class RideGroupScreen extends StatefulWidget {
  final Widget? roster;
  final bool active;
  final Future<void> Function()? onRefreshEvent;
  final RideGroupApi api;
  final int self;
  final StateStreamable<UserPositionsState> people;
  const RideGroupScreen({
    super.key,
    this.roster,
    this.active = true,
    this.onRefreshEvent,
    required this.api,
    required this.self,
    required this.people,
  });

  static Future<void> open(
    BuildContext context,
    int eventId,
    int self,
    UserPositionsBloc people,
  ) {
    final api = RideGroupApi(context.read<DioClient>(), eventId);
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RideGroupScreen(api: api, self: self, people: people),
      ),
    );
  }

  @override
  State<RideGroupScreen> createState() => _RideGroupScreenState();
}

class _RideGroupScreenState extends State<RideGroupScreen>
    with WidgetsBindingObserver {
  late final RideGroupApi _api = widget.api;
  RideGroup? _group;
  CrewWatch? get _crew => switch (widget.people) {
    UserPositionsBloc bloc => bloc.crew,
    _ => null,
  };
  RoadbookService? _directions;
  final _elapsed = Stopwatch();
  Map<int, int> _positions = {};
  StreamSubscription<UserPositionsState>? _subscription;
  Timer? _timer;
  String? _error;
  bool _saving = false, _reading = false, _denied = false;
  bool _foreground = false, _current = false;
  bool get _visible => mounted && widget.active && _foreground && _current;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? true;
    _sync();
  }

  @override
  void didUpdateWidget(RideGroupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  // Only the visible roster polls. Ride and guidance maintain their own
  // shared CrewWatch while they cover this route.
  void _sync({bool refresh = true}) {
    if (!_visible || _denied) {
      _timer?.cancel();
      _timer = null;
      _subscription?.cancel();
      _subscription = null;
      // Ignore a late read, but let a submitted change finish.
      if (_reading && !_visible) {
        _request++;
        _reading = false;
      }
      return;
    }
    if (_timer != null) return;
    _onPositions(widget.people.state);
    _subscription = widget.people.stream.listen(_onPositions);
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      final live = _group?.live == true;
      if (live) {
        _crew?.tick();
        setState(() {});
      }
      if (timer.tick % (live ? 2 : 6) == 0) _refresh();
    });
    if (refresh) _refresh();
  }

  // This screen only needs the freshness of already shared positions. Never
  // request location for the roster or send coordinates to the group API.
  void _onPositions(UserPositionsState state) {
    _positions = {
      for (final p in state.userPositions)
        p.userId: p.time.millisecondsSinceEpoch,
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _directions?.close();
      // Regrouping guidance can be opened without a Ride dashboard underneath.
      if (_crew?.guiding != true) _crew?.invalidate();
    }
    _sync();
  }

  Future<void> _refresh() => _load();

  Future<void> _load([Map<String, dynamic>? change]) async {
    if (!mounted || _saving || !_foreground || !widget.active) return;
    final writing = change != null;
    // A sheet may return its result just before didChangeDependencies
    // reports the underlying route as current again.
    if (writing ? _denied : !_current || _reading) return;
    final id = ++_request;
    setState(() {
      _saving = writing;
      _reading = !writing;
    });
    String? error;
    bool conflict = false;
    bool phaseChanged = false;
    try {
      if (_denied) {
        await widget.onRefreshEvent?.call();
        // A new membership or event phase replaces this tab.
        await WidgetsBinding.instance.endOfFrame;
        if (!_visible || id != _request) return;
      }
      final group = await _api.request(change);
      if (!mounted || id != _request) return;
      final previous = _group;
      if (!const {'Pending', 'Scheduled', 'Now'}.contains(group.phase)) {
        phaseChanged =
            !_denied &&
            (group.phase == 'Finished' || group.phase == 'Cancelled');
        _denied = true;
        _group = null;
        error = 'Le suivi du groupe est terminé. Actualisez la sortie.';
      } else if (group.self != widget.self || group.byId(widget.self) == null) {
        _denied = true;
        _group = null;
        error = 'Ce groupe n’est plus accessible.';
      } else {
        phaseChanged =
            previous != null &&
            (previous.phase != group.phase || previous.finish != group.finish);
        _denied = false;
        _group = group;
        if (_visible) _crew?.update(group);
        _elapsed
          ..reset()
          ..start();
      }
    } on GroupSessionChanged {
      if (!mounted || id != _request) return;
      _group = null;
      _denied = true;
      error = 'Le compte a changé. Rouvrez la sortie.';
    } on DioException catch (e) {
      if (!mounted || id != _request) return;
      final status = e.response?.statusCode;
      if (status == 403 || status == 401 || status == 404) {
        _group = null;
        _denied = true;
        error = 'Accès indisponible. Vérifiez votre inscription et l’état de la sortie.';
      } else if (status == 409 && writing) {
        conflict = true;
      } else if (status == 400) {
        error = 'Cette modification est impossible. Vérifiez la composition du groupe.';
      } else {
        error = writing
            ? 'Envoi non confirmé. Actualisez le groupe avant de réessayer.'
            : 'Actualisation impossible. Vérifiez votre connexion.';
      }
    } catch (_) {
      error = 'Groupe temporairement indisponible.';
    }
    if (!mounted || id != _request) return;
    if (_denied) _crew?.invalidate();
    setState(() {
      _error = error;
      _reading = false;
      _saving = false;
    });
    _sync(refresh: false);
    if (phaseChanged && _visible) {
      // Refresh the parent once so it can switch from preparation to Ride,
      // or replace the live board with the recap when the event ends.
      await widget.onRefreshEvent?.call();
      return;
    }
    if (conflict && _visible) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Le groupe a changé. Vérifiez la nouvelle répartition.',
          ),
        ),
      );
      await _refresh();
    }
  }

  Future<void> _join(Meeting meeting) async {
    final session = _api.session;
    final watch = _crew;
    if (!_visible ||
        _denied ||
        _directions != null ||
        session == null ||
        watch == null ||
        !watch.stillCurrent(meeting)) {
      return;
    }
    final auth = context.read<AuthBloc>();
    final position = await showGroupSheet<Position>(
      context,
      SignalSheet.regroup(destination: meeting.name),
    );
    if (!mounted || position == null || !_foreground) return;
    bool valid() =>
        mounted &&
        !_denied &&
        widget.active &&
        _foreground &&
        auth.state.authSession?.key == session &&
        ModalRoute.of(context)?.isCurrent == true &&
        watch.stillCurrent(meeting);
    void message(String text) {
      if (mounted && _foreground) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(text)));
      }
    }

    const changed =
        'Le groupe ou le point de rendez-vous a changé. Actualisez la sortie.';
    if (!valid()) {
      message(changed);
      return;
    }
    final router = RoadbookService(_api.client, session, _api.eventId, null);
    setState(() => _directions = router);
    try {
      final stage = watch.currentStage();
      if (stage == null) return;
      final data = await crewLeg(
        position,
        meeting,
        router.route,
        activity: stage.activity,
      );
      if (!valid()) {
        message(changed);
        return;
      }
      final track = await compute(prepareCrewLeg, data);
      if (!mounted) return;
      if (!valid()) {
        message(changed);
        return;
      }
      await openGuidance(
        context,
        title: meeting.name,
        activity: stage.activity,
        eventId: _api.eventId,
        regrouping: true,
        track: Future.value(track),
        crew: watch,
      );
    } on FormatException catch (e) {
      message(e.message);
    } catch (_) {
      message('Calcul indisponible. Vérifiez votre connexion et réessayez.');
    } finally {
      router.close();
      if (mounted) setState(() => _directions = null);
    }
  }

  Future<void> _edit(Widget sheet) async {
    if (!_visible || _saving || _denied) return;
    final change = await groupSheet(context, sheet);
    if (change == null || !mounted || _denied) return;
    if (change['action'] == 'openCrew') {
      await CoordinationPage.open(
        context,
        _api.eventId,
        widget.self,
        initial: DayTab.requests,
        target: change['target'],
      );
      return;
    }
    await _load(change);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _subscription?.cancel();
    _directions?.close();
    _api.close();
    super.dispose();
  }

  Widget _placeholder(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final error = _error;
    final library = context.read<OfflineLibrary?>();
    final panel = Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 12,
              children: [
                Icon(
                  _denied
                      ? Icons.lock_outline_rounded
                      : error == null
                      ? Icons.groups_rounded
                      : Icons.cloud_off_rounded,
                  color: colors.secondary,
                ),
                Expanded(child: Text(error ?? 'Chargement du groupe…')),
              ],
            ),
            if (_reading)
              const LinearProgressIndicator(minHeight: 3)
            else if (error != null &&
                (!_denied || widget.onRefreshEvent != null))
              OutlinedButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: Text(_denied ? 'Actualiser la sortie' : 'Réessayer'),
              ),
            if (!_denied && error != null && library != null)
              TextButton.icon(
                onPressed: () => openOffline(context, library),
                icon: const Icon(Icons.download_for_offline_outlined),
                label: const Text('Sorties hors connexion'),
              ),
          ],
        ),
      ),
    );
    if (widget.roster == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BackButton(),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: panel,
              ),
            ),
          ),
        ],
      );
    }
    return EventDetailsTabScrollWrapper(
      scrollViewKey: 'event_group',
      child: Padding(
        padding: EventDetailsTabScrollWrapper.contentPadding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [if (!_denied) widget.roster!, panel],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
    final content = group == null
        ? _placeholder(context)
        : GroupBoard(
            roster: widget.roster,
            tools: group.draft
                ? null
                : RideActions(
                    children: [
                      RideAction(
                        icon: Icons.merge_rounded,
                        label: 'Regroupements',
                        detail: Text(
                          group.live
                              ? 'Présences, consignes et prochains départs'
                              : 'Départs, embranchements et rendez-vous',
                        ),
                        onTap: () => CoordinationPage.open(
                          context,
                          _api.eventId,
                          widget.self,
                          initial: group.live ? DayTab.next : DayTab.departures,
                        ),
                      ),
                      if (group.live)
                        RideAction(
                          icon: Icons.support_rounded,
                          label: BoardTool.assistance.title,
                          detail: Text(
                            group.me.needsHelp &&
                                    currentSignal(
                                      group.me,
                                      group.now + _elapsed.elapsedMilliseconds,
                                    )
                                ? 'Compléter mon statut par une demande d’aide'
                                : 'Demander ou proposer de l’aide',
                          ),
                          onTap: () => BoardPage.open(
                            context,
                            _api,
                            widget.self,
                            tool: BoardTool.assistance,
                          ),
                        ),
                      RideAction(
                        icon: Icons.forum_outlined,
                        label: BoardTool.messages.title,
                        detail: const Text('Annonces, discussion et sondages'),
                        onTap: () => BoardPage.open(context, _api, widget.self),
                      ),
                      RideAction(
                        icon: Icons.alt_route_rounded,
                        label: BoardTool.plans.title,
                        detail: const Text(
                          'Variantes et points de regroupement',
                        ),
                        onTap: () => BoardPage.open(
                          context,
                          _api,
                          widget.self,
                          tool: BoardTool.plans,
                        ),
                      ),
                      if (group.live)
                        RideAction(
                          icon: Icons.fact_check_outlined,
                          label: BoardTool.rollCall.title,
                          detail: const Text(
                            'Personnes et montures par rythme',
                          ),
                          onTap: () => BoardPage.open(
                            context,
                            _api,
                            widget.self,
                            tool: BoardTool.rollCall,
                          ),
                        ),
                      RideAction(
                        icon: Icons.schedule_outlined,
                        label: BoardTool.finish.title,
                        detail: Text(
                          group.finish == null
                              ? 'Horaires et partage GPS'
                              : 'Fin prévue · ${finishTime(group.finish!)}',
                        ),
                        onTap: () => BoardPage.open(
                          context,
                          _api,
                          widget.self,
                          tool: BoardTool.finish,
                        ),
                      ),
                    ],
                  ),
            crew: _crew == null
                ? null
                : ListenableBuilder(
                    listenable: _crew!,
                    builder: (context, _) {
                      final watch = _crew!;
                      final report = watch.report;
                      if (report == null) return const SizedBox.shrink();
                      return CrewPanel(
                        report: report,
                        connected: watch.connected,
                        loading: watch.loading,
                        busy: _directions != null,
                        onJoin: _join,
                      );
                    },
                  ),
            group: group,
            positions: _positions,
            now: group.now + _elapsed.elapsedMilliseconds,
            onRefresh: _refresh,
            saving: _saving,
            error: _error,
            onAttendance: (member) =>
                _edit(AttendanceSheet(group: group, member: member)),
            onSignal: () => _edit(
              SignalSheet(
                current:
                    currentSignal(
                      group.me,
                      group.now + _elapsed.elapsedMilliseconds,
                    )
                    ? group.me.signal
                    : null,
              ),
            ),
            onAssign: (member) =>
                _edit(AssignmentSheet(group: group, member: member)),
          );
    if (widget.roster != null) return content;
    return Scaffold(body: SafeArea(child: content));
  }
}
