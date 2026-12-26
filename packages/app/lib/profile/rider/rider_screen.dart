import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import 'achievements.dart';
import 'garage.dart';
import 'logbook.dart';
import '../../offline/library.dart';
import '../../solo/solo_page.dart';
import 'rider_atlas.dart';
import 'rider_journal.dart';
import 'rider_service.dart';

enum RiderTab {
  journal('Carnet', Icons.auto_stories_outlined),
  garage('Garage', Icons.two_wheeler_rounded),
  badges('Badges', Icons.workspace_premium_outlined);

  final String label;
  final IconData icon;
  const RiderTab(this.label, this.icon);
}

class RiderEntry extends StatelessWidget {
  final int owner;
  const RiderEntry({super.key, required this.owner});

  static Future<void> open(
    BuildContext context, {
    required int owner,
    RiderTab tab = RiderTab.journal,
    int? fromEvent,
    int? journeyId,
  }) async {
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession?.key;
    if (session == null) return;
    final library = context.read<OfflineLibrary?>();
    final service = RiderService(
      context.read<DioClient>(),
      session,
      owner,
      privateRides: library?.session == session
          ? library?.soloRides ?? const []
          : const [],
    );
    final navigator = Navigator.of(context);
    final origin = ModalRoute.of(context);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => BlocListener<AuthBloc, AuthState>(
          bloc: auth,
          listenWhen: (_, state) => state.authSession?.key != session,
          listener: (_, _) {
            service.close();
            if (origin?.isActive == true) {
              navigator.popUntil((r) => r == origin);
            }
          },
          child: RiderScreen(
            source: service,
            initialTab: tab,
            fromEvent: fromEvent,
            journeyId: journeyId,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Material(
        color: c.primaryContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.secondary.withValues(alpha: .28)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        'Mon espace moto',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Tooltip(
                      message: 'Visible uniquement par vous',
                      child: Icon(
                        Icons.lock_outline_rounded,
                        color: c.onPrimaryContainer,
                        size: 16,
                      ),
                    ),
                  ],
                ),
              ),
              LayoutBuilder(
                builder: (context, size) {
                  final stack =
                      size.maxWidth <
                      17 * MediaQuery.textScalerOf(context).scale(14);
                  final actions = [
                    for (final tab in RiderTab.values)
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => open(context, owner: owner, tab: tab),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Flex(
                            direction: stack ? Axis.horizontal : Axis.vertical,
                            spacing: stack ? 12 : 6,
                            children: [
                              Icon(tab.icon, color: c.secondary),
                              Text(
                                tab.label,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ];
                  if (stack) return Column(children: actions);
                  return Row(
                    children: [
                      for (final action in actions) Expanded(child: action),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RiderScreen extends StatefulWidget {
  final RiderSource source;
  final RiderTab initialTab;
  final int? fromEvent;
  final int? journeyId;
  final Future<RiderAtlas> Function(List<RiderJson>, int) buildAtlas;
  const RiderScreen({
    super.key,
    required this.source,
    this.initialTab = RiderTab.journal,
    this.fromEvent,
    this.journeyId,
    this.buildAtlas = RiderAtlas.build,
  });
  @override
  State<RiderScreen> createState() => _RiderScreenState();
}

class _RiderScreenState extends State<RiderScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(
    length: RiderTab.values.length,
    initialIndex: widget.initialTab.index,
    vsync: this,
  );
  bool _atlasDeferred = false;
  bool _opening = false;
  late JournalScope _scope =
      widget.fromEvent == null && widget.journeyId == null
      ? JournalScope.all
      : JournalScope.selection;
  Logbook? _book;
  RiderAtlas? _atlas;
  bool _busy = false, _failed = false;
  int _revision = 0;
  int _loaded = 0;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    _load();
  }

  void _onTab() {
    if (!mounted) return;
    if (_atlasDeferred && _tabs.index != RiderTab.garage.index) {
      _atlasDeferred = false;
      unawaited(_trace(_book!));
    }
    setState(() {});
  }

  @override
  void dispose() {
    _revision++;
    widget.source.close();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final book = await widget.source.load();
      if (!mounted) return;
      setState(() {
        _book = book;
        if (_scope != JournalScope.selection &&
            (!book.records.any((r) => r.id < 0) ||
                !book.records.any((r) => r.id > 0))) {
          _scope = JournalScope.all;
        }
      });
      _updateAtlas(book);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Garage/maintenance shortcuts don't need to download the whole riding history.
  void _updateAtlas(Logbook book) {
    _atlasDeferred = _tabs.index == RiderTab.garage.index;
    if (!_atlasDeferred) {
      unawaited(_trace(book));
    } else {
      _revision++;
      _atlas = null;
      _loaded = 0;
    }
  }

  Future<void> _trace(Logbook book) async {
    final version = ++_revision;
    setState(() {
      _atlas = null;
      _loaded = 0;
    });
    final paths = <RiderJson>[];
    final ids = book.records.map((r) => r.id).toList();
    // /rider/outlines accepts up to 16 recordings. Overlap at most two
    // batches and keep results in journal order even on partial failure.
    const limit = 16;
    Future<List<RiderJson>> batch(int start) async {
      try {
        return await widget.source.outlines(
          ids.sublist(start, math.min(start + limit, ids.length)),
        );
      } catch (_) {
        return const [];
      }
    }

    for (var i = 0; i < ids.length; i += 2 * limit) {
      final results = await Future.wait([
        batch(i),
        if (i + limit < ids.length) batch(i + limit),
      ]);
      if (!mounted || version != _revision) return;
      for (final rows in results) {
        paths.addAll(rows);
      }
      setState(() => _loaded = math.min(i + 2 * limit, ids.length));
    }
    try {
      final atlas = await widget.buildAtlas(paths, ids.length);
      if (mounted && version == _revision) setState(() => _atlas = atlas);
    } catch (_) {
      if (mounted && version == _revision) {
        setState(() => _atlas = RiderAtlas(uncharted: ids.length));
      }
    }
  }

  Future<void> _openEvent(int id) async {
    if (_opening) return;
    if (widget.fromEvent == id) {
      Navigator.pop(context);
      return;
    }
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession?.key;
    if (session == null) return;
    final origin = ModalRoute.of(context);
    bool current() =>
        session == auth.state.authSession?.key && origin?.isCurrent == true;
    setState(() => _opening = true);
    try {
      final details = await context
          .read<EventRepository>()
          .fetchEventDetails(id)
          .timeout(const Duration(seconds: 5));
      if (!mounted || !current()) return;
      unawaited(
        context.router.push<void>(
          EventDetailsRoute(
            event: details.event.toMinimalEvent(),
            animate: false,
          ),
        ),
      );
    } catch (_) {
      if (!mounted || !current()) return;
      final library = context.read<OfflineLibrary?>();
      if (library != null &&
          !library.closed &&
          library.session == session &&
          library.packs.containsKey(id)) {
        openOffline(context, library, id);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Impossible d’ouvrir cette sortie. Réessayez plus tard.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<bool> _save(RiderJson edit) async {
    if (!mounted || _busy) return false;
    setState(() => _busy = true);
    try {
      final book = await widget.source.load(edit);
      if (!mounted) return false;
      final old = _book!.records;
      setState(() {
        _book = book;
        _failed = false;
      });
      if (old.length != book.records.length ||
          old.indexed.any((e) => book.records[e.$1].id != e.$2.id)) {
        _updateAtlas(book);
      }
      return true;
    } catch (_) {
      if (mounted && edit['action'] != 'save') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Modification impossible. Actualisez le carnet et réessayez.',
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Mon espace moto',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (context.select<OfflineLibrary?, bool>(
            (l) => l?.soloRides.isNotEmpty == true,
          ))
            IconButton(
              tooltip: 'Mes balades privées',
              icon: const Icon(Icons.lock_outline_rounded),
              onPressed: () async {
                await openPersonal(context, history: true);
                if (mounted) await _load();
              },
            ),
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            SizedBox(
              height: 4,
              child: _busy || _opening ? const LinearProgressIndicator() : null,
            ),
            if (_failed)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Text(
                      'Impossible de mettre le carnet à jour.',
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Réessayer'),
                    ),
                  ],
                ),
              ),
            if (book != null) ...[
              GlassTabBar(
                controller: _tabs,
                compactIndex: _tabs.index,
                showCompactLabels: true,
                items: [
                  for (final tab in RiderTab.values)
                    GlassTabItem(icon: tab.icon, label: tab.label),
                ],
              ),
              Expanded(
                child: AbsorbPointer(
                  absorbing: _busy || _opening,
                  child: ContentReveal(
                    animateOnMount: true,
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        RiderJournal(
                          book: book,
                          atlas: _atlas,
                          loaded: _loaded,
                          save: _save,
                          garage: () => _tabs.animateTo(RiderTab.garage.index),
                          fromEvent: widget.fromEvent,
                          journeyId: widget.journeyId,
                          openEvent: _openEvent,
                          scope: _scope,
                          setScope: (scope) => setState(() => _scope = scope),
                          refresh: _load,
                        ),
                        Garage(book: book, save: _save, source: widget.source),
                        Achievements(
                          book: book,
                          atlas: _atlas,
                          now: DateTime.now(),
                          journal: () {
                            setState(() => _scope = JournalScope.all);
                            _tabs.animateTo(RiderTab.journal.index);
                          },
                          garage: () => _tabs.animateTo(RiderTab.garage.index),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
