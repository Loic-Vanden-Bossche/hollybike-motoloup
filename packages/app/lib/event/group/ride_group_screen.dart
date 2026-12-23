import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';

import 'crew_tracker.dart';
import 'crew_watch.dart';
import 'crew_route.dart';
import 'crew_panel.dart';
import 'group_board.dart';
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
  final RideGroupApi api;
  final int self;
  final StateStreamable<UserPositionsState> people;
  const RideGroupScreen({
    super.key,
    this.roster,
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
  late final StreamSubscription<UserPositionsState> _subscription;
  late final Timer _timer;
  String? _error;
  bool _saving = false, _reading = false, _foreground = true, _denied = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _onPositions(widget.people.state);
    _subscription = widget.people.stream.listen(_onPositions);
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!_foreground || _denied) return;
      if (_group?.live == true) _crew?.tick();
      if (_group != null) setState(() {});
      if (timer.tick % (_group?.live == true ? 2 : 6) == 0 &&
          !_reading &&
          !_saving) {
        _refresh();
      }
    });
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
    } else if (!_saving && !_denied) {
      _refresh();
    }
  }

  Future<void> _refresh() => _load();

  Future<void> _load([Map<String, dynamic>? change]) async {
    if (!mounted || _saving || !_foreground) return;
    final id = ++_request;
    final writing = change != null;
    setState(() {
      _saving = writing;
      _reading = !writing;
    });
    String? error;
    bool conflict = false;
    try {
      final group = await _api.request(change);
      if (!mounted || id != _request) return;
      if (group.self != widget.self || group.byId(widget.self) == null) {
        _denied = true;
        _group = null;
        error = 'Ce groupe n’est plus accessible.';
      } else {
        _group = group;
        if (_foreground) _crew?.update(group);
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
      } else if (status == 409) {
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
    if (conflict) {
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
    if (_directions != null ||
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
      final data = await crewLeg(position, meeting, router.route);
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
    if (_saving || _denied) return;
    final change = await groupSheet(context, sheet);
    if (change != null && mounted && !_denied) await _load(change);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    _subscription.cancel();
    _directions?.close();
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
    final content = group == null
        ? Stack(
            children: [
              if (widget.roster == null)
                const Positioned(top: 8, left: 8, child: BackButton()),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _error == null
                      ? const CircularProgressIndicator()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 16,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            if (!_denied)
                              FilledButton.icon(
                                onPressed: _reading ? null : _refresh,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Réessayer'),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          )
        : GroupBoard(
            roster: widget.roster,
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
            onSignal: () => _edit(SignalSheet(current: group.me.signal)),
            onAssign: (member) =>
                _edit(AssignmentSheet(group: group, member: member)),
          );
    if (widget.roster != null) return content;
    return Scaffold(body: SafeArea(child: content));
  }
}
