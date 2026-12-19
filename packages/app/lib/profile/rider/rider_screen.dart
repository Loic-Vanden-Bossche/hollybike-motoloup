import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:material_ui/material_ui.dart';

import 'achievements.dart';
import 'garage.dart';
import 'logbook.dart';
import '../../offline/library.dart';
import '../../solo/solo_page.dart';
import 'rider_atlas.dart';
import 'rider_journal.dart';
import 'rider_service.dart';

class RiderEntry extends StatelessWidget {
  final int owner;
  const RiderEntry({super.key, required this.owner});

  static void open(BuildContext context, {required int owner}) {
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
    navigator.push(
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
          child: RiderScreen(source: service),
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
        child: InkWell(
          onTap: () => open(context, owner: owner),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              spacing: 12,
              children: [
                CircleAvatar(
                  backgroundColor: c.secondaryContainer,
                  foregroundColor: c.secondary,
                  child: const Icon(Icons.two_wheeler_rounded),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        'Mon espace moto',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Carnet de route, garage et badges',
                        style: TextStyle(
                          fontSize: 13,
                          color: c.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_rounded, color: c.secondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RiderScreen extends StatefulWidget {
  final RiderSource source;
  final Future<RiderAtlas> Function(List<RiderJson>, int) buildAtlas;
  const RiderScreen({
    super.key,
    required this.source,
    this.buildAtlas = RiderAtlas.build,
  });
  @override
  State<RiderScreen> createState() => _RiderScreenState();
}

class _RiderScreenState extends State<RiderScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);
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
    if (mounted) setState(() {});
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
      setState(() => _book = book);
      unawaited(_trace(book));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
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
    for (var i = 0; i < ids.length; i += 8) {
      if (!mounted || version != _revision) return;
      final end = math.min(i + 8, ids.length);
      try {
        paths.addAll(await widget.source.outlines(ids.sublist(i, end)));
      } catch (_) {
        // A missing file or interrupted batch need not hide the rest of the atlas.
      }
      if (!mounted || version != _revision) return;
      setState(() => _loaded = end);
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
        unawaited(_trace(book));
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
            if (_busy) const LinearProgressIndicator(),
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
                items: const [
                  GlassTabItem(
                    icon: Icons.auto_stories_outlined,
                    label: 'Carnet',
                  ),
                  GlassTabItem(
                    icon: Icons.two_wheeler_rounded,
                    label: 'Garage',
                  ),
                  GlassTabItem(
                    icon: Icons.workspace_premium_outlined,
                    label: 'Badges',
                  ),
                ],
              ),
              Expanded(
                child: AbsorbPointer(
                  absorbing: _busy,
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      RiderJournal(
                        book: book,
                        atlas: _atlas,
                        loaded: _loaded,
                        save: _save,
                        garage: () => _tabs.animateTo(1),
                        refresh: _load,
                      ),
                      Garage(book: book, save: _save, source: widget.source),
                      Achievements(
                        book: book,
                        atlas: _atlas,
                        now: DateTime.now(),
                      ),
                    ],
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
