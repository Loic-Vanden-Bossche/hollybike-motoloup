import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart' show SessionKey;
import 'package:hollybike/cycling/cycle_picker.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/widgets/user_journey_modal.dart';

import '../../offline/pack.dart' show accountFolder;
import '../../solo/solo_ride.dart';
import '../widgets/journey_outlines.dart';
import 'journal_filter.dart';
import 'achievements.dart';
import 'garage.dart';
import 'logbook.dart';
import 'maintenance/maintenance_page.dart';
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

/// Keep the profile and garage headings consistent even before the first ride.
/// Re-read local bikes when returning from the editor, not on every GPS update.
class _RiderTitle extends StatefulWidget {
  final SessionKey? session;
  final bool hasRides;
  final TextStyle? style;
  const _RiderTitle({
    required this.session,
    required this.hasRides,
    this.style,
  });

  @override
  State<_RiderTitle> createState() => _RiderTitleState();
}

class _RiderTitleState extends State<_RiderTitle> {
  Future<List<CycleProfile>>? _cycles;
  bool _visible = false;

  void _read() {
    final session = widget.session;
    _cycles = session == null ? null : CycleGarage(session).load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) != false;
    if (visible && !_visible) _read();
    _visible = visible;
  }

  @override
  void didUpdateWidget(_RiderTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) _read();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<CycleProfile>>(
    key: ValueKey(widget.session),
    future: _cycles,
    builder: (context, snapshot) => Text(
      widget.hasRides || snapshot.data?.isNotEmpty == true
          ? 'Mes deux-roues'
          : 'Mon espace moto',
      style: widget.style,
      maxLines: widget.style == null ? 1 : null,
      overflow: widget.style == null ? TextOverflow.ellipsis : null,
    ),
  );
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
      library: library,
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
    final lib = context.watch<OfflineLibrary?>();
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
                      child: _RiderTitle(
                        session: lib?.session,
                        hasRides:
                            lib?.soloRides.any(
                              (r) => r.owner == owner && r.cycle != null,
                            ) ??
                            false,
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
  final RiderSource? source;
  final int? owner;
  final MinimalUser? user;
  final OfflineLibrary? library;
  final Future<void> Function(SoloRide)? onOpen;
  final VoidCallback? onCreate;

  const RiderScreen.history({
    super.key,
    required int this.owner,
    this.user,
    this.library,
    this.onOpen,
    this.onCreate,
  }) : source = null,
       initialTab = RiderTab.journal,
       fromEvent = null,
       journeyId = null,
       buildAtlas = RiderAtlas.build;

  final RiderTab initialTab;
  final int? fromEvent;
  final int? journeyId;
  final Future<RiderAtlas> Function(List<RiderJson>, int) buildAtlas;
  const RiderScreen({
    super.key,
    required RiderSource this.source,
    this.initialTab = RiderTab.journal,
    this.fromEvent,
    this.journeyId,
    this.buildAtlas = RiderAtlas.build,
  }) : owner = null,
       user = null,
       library = null,
       onOpen = null,
       onCreate = null;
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
  bool get _embedded => widget.owner != null;
  late final _filter = JournalFilter(
    widget.fromEvent != null || widget.journeyId != null
        ? JournalScope.selection
        : !_embedded
        ? JournalScope.all
        : widget.user == null
        ? JournalScope.solo
        : JournalScope.club,
  );
  late final RiderSource? _source;
  JourneyOutlines? _outlines;
  bool _localOnly = false;
  bool _saving = false;
  AppLifecycleListener? _lifecycle;

  Logbook? _book;
  RiderAtlas? _atlas;
  bool _busy = false, _failed = false;
  int _revision = 0;
  int _loaded = 0;
  OfflineLibrary? _library;
  int? _privateGeneration;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    if (_embedded) {
      final session = context.read<AuthBloc?>()?.state.authSession?.key;
      final lib = widget.library ?? context.read<OfflineLibrary?>();
      if (session == null) {
        _source = null;
        // A purely local library has no club API or authenticated session.
        if (lib != null && lib.session == null && !lib.closed) {
          _book = _privateBook(lib);
          _localOnly = true;
        } else {
          _failed = true;
        }
        return;
      }
      _source = RiderService(
        context.read<DioClient>(),
        session,
        widget.owner!,
        library: lib,
      );
      _outlines = JourneyOutlines(_source!, lazy: true);
    } else {
      _source = widget.source;
    }
    if (_source case final RiderService rider) {
      _library = rider.library;
      _privateGeneration = rider.verifiedLibrary?.privateSync?.generation;
      _library?.addListener(_personalChanged);
    }
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_failed && mounted) unawaited(_load());
      },
    );
    _load();
  }

  void _personalChanged() {
    final source = _source as RiderService;
    final generation = source.verifiedLibrary?.privateSync?.generation;
    if (generation == null || generation == _privateGeneration) return;
    _privateGeneration = generation;
    if (!mounted || _book == null) return;
    final book = source.withPersonal(_book!);
    setState(() => _book = book);
    _updateAtlas(book);
  }

  Future<void> _refreshJournal() async {
    if (_source case final RiderService rider) {
      await rider.verifiedLibrary?.privateSync?.refresh();
    }
    await _load();
  }

  Logbook _privateBook(OfflineLibrary lib) => Logbook.local(
    widget.owner!,
    lib.soloRides
        .where((r) => r.owner == widget.owner && r.saved)
        .map((r) => r.record),
  );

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
    _library?.removeListener(_personalChanged);
    _revision++;
    _lifecycle?.dispose();
    _filter.input.dispose();
    if (_outlines == null) _source?.close();
    _outlines?.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || _busy) return;
    final source = _source;
    if (source == null) {
      if (widget.library case final lib?
          when !lib.closed && lib.session == null) {
        setState(() => _book = _privateBook(lib));
      }
      return;
    }
    setState(() => _busy = true);
    try {
      if (source is LocalJournal && (_book == null || _localOnly)) {
        final local = await (source as LocalJournal).localBook();
        if (!mounted) return;
        setState(() {
          _book = local;
          _localOnly = true;
        });
        if (local.records.isNotEmpty && _atlas == null) _updateAtlas(local);
      }
      final book = await source.load();
      if (!mounted) return;
      setState(() {
        _book = book;
        _localOnly = false;
        _failed = false;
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
    if (_embedded) return;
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
      _atlas = _atlas?.only(book.records.map((r) => r.id));
      _loaded = 0;
    });
    final paths = <RiderJson>[];
    final ids = book.records.map((r) => r.id).toList();
    // /rider/outlines accepts up to 16 recordings. Overlap at most two
    // batches and keep results in journal order even on partial failure.
    const limit = 16;
    Future<List<RiderJson>> batch(int start) async {
      try {
        return await _source!.outlines(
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
    setState(() => _busy = _saving = true);
    try {
      final source = _source!;
      final Logbook book;
      if (source is RiderService &&
          edit['action'] == 'correct' &&
          edit['journey'] < 0) {
        await source.correctLocal(edit);
        if (!mounted) return false;
        book = source.withPersonal(_book!);
      } else {
        book = await source.load(edit);
      }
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
      if (mounted) setState(() => _busy = _saving = false);
    }
  }

  Future<void> _details(Recording record, {bool map = false}) async {
    final service = _source;
    if (_opening || record.id <= 0 || service is! RiderService) return;
    final origin = ModalRoute.of(context);
    setState(() => _opening = true);
    try {
      final journey = await service.details(record.id);
      if (!mounted ||
          origin?.isCurrent != true ||
          context.read<AuthBloc>().state.authSession?.key != service.session) {
        return;
      }
      if (map && journey.file.isNotEmpty) {
        unawaited(
          context.router.push<void>(
            UserJourneyMapRoute(
              journeyId: journey.id,
              fileUrl: journey.file,
              eventId: journey.eventId,
              stepId: journey.stepId,
              title: record.label,
            ),
          ),
        );
      } else {
        unawaited(
          UserJourneyModal(
            journey: journey,
            user: widget.user,
            isCurrentEvent: false,
            onDeleted: () {
              if (mounted) unawaited(_load());
            },
          ).show(context),
        );
      }
    } catch (_) {
      if (mounted && origin?.isCurrent == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Trajet du club indisponible.'),
            action: SnackBarAction(
              label: 'Réessayer',
              onPressed: () {
                if (mounted) _details(record, map: map);
              },
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _garage() async {
    if (!_embedded) {
      _tabs.animateTo(RiderTab.garage.index);
      return;
    }
    await RiderEntry.open(context, owner: widget.owner!, tab: RiderTab.garage);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final source = _source;
    final notice =
        _failed || _localOnly && _busy && _filter.scope != JournalScope.solo
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _failed
                        ? 'Données du club indisponibles'
                        : 'Actualisation du club…',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (_failed)
                  TextButton(
                    onPressed: _busy ? null : _load,
                    child: const Text('Réessayer'),
                  ),
              ],
            ),
          )
        : null;
    final status = <Widget>[
      SizedBox(
        height: 4,
        child: _busy || _opening ? const LinearProgressIndicator() : null,
      ),
      if (notice != null &&
          (book == null || !_embedded && _tabs.index != RiderTab.journal.index))
        notice,
    ];
    final journal = book == null
        ? null
        : RiderJournal(
            book: book,
            atlas: _atlas,
            loaded: _loaded,
            save: _save,
            garage: _garage,
            fromEvent: widget.fromEvent,
            journeyId: widget.journeyId,
            openEvent: _openEvent,
            filter: _filter,
            notice: notice,
            changed: () => setState(() {}),
            refresh: _refreshJournal,
            localOnly: _localOnly,
            embedded: _embedded,
            nested: widget.user != null,
            library: source is RiderService
                ? source.verifiedLibrary
                : widget.library,
            onOpen: widget.onOpen,
            outlines: _outlines,
            cacheScope: source is RiderService
                ? accountFolder(source.session)
                : null,
            details: source is RiderService ? _details : null,
          );
    if (_embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...status,
          if (journal != null) Expanded(child: journal),
          if (widget.onCreate != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: FilledButton.icon(
                onPressed: widget.onCreate,
                icon: const Icon(Icons.add_road_rounded),
                label: const Text('Nouvelle balade'),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: _RiderTitle(
          session: source is RiderService ? source.session : null,
          hasRides: book?.records.any((r) => r.cycle != null) ?? false,
        ),
        actions: [
          if (context.select<OfflineLibrary?, bool>(
            (l) => l?.privateSync != null || l?.soloRides.isNotEmpty == true,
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
            onPressed: _busy ? null : _refreshJournal,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            ...status,
            if (book != null && journal != null && source != null) ...[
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
                  absorbing: _saving || _opening,
                  child: ContentReveal(
                    animateOnMount: true,
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        journal,
                        if (_localOnly)
                          ListView(
                            children: [
                              if (source is RiderService)
                                OutlinedButton.icon(
                                  icon: const Icon(
                                    Icons.directions_bike_outlined,
                                  ),
                                  label: const Text('Mes vélos'),
                                  onPressed: () => chooseCycle(
                                    context,
                                    source.session,
                                    manage: true,
                                  ),
                                ),
                              TextButton.icon(
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Actualiser le garage'),
                                onPressed: _busy ? null : _load,
                              ),
                            ],
                          )
                        else
                          Garage(
                            book: book,
                            save: _save,
                            source: source,
                            refresh: _load,
                          ),
                        Achievements(
                          book: book,
                          atlas: _atlas,
                          localOnly: _localOnly,
                          discoveries: _atlas == null
                              ? null
                              : (kind) =>
                                    journal.openPlaces(context, _atlas!, kind),
                          maintenance: (bike) async {
                            await openMaintenance(context, source, bike);
                            if (mounted) await _load();
                          },
                          now: DateTime.now(),
                          journal: () {
                            setState(
                              () => _filter
                                ..reset()
                                ..scope = JournalScope.all,
                            );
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
