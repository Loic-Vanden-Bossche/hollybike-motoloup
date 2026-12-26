import 'dart:async';

import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alert_settings.dart';
import 'background/notification_nav_intent.dart';
import 'inbox.dart';
import 'notice_card.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({
    super.key,
    required this.api,
    required this.onEvent,
    required this.onPermissionGranted,
  });
  final InboxApi api;
  final void Function(int, NoticeTarget) onEvent;
  final VoidCallback onPermissionGranted;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> with WidgetsBindingObserver {
  final _items = <InboxEntry>[];
  final _scroll = ScrollController();
  InboxPage? _page;
  int _unread = 0;
  int _through = 0;
  bool _onlyUnread = false;
  bool? _loadedFilter;
  bool _loading = false;
  bool _saving = false;
  bool _failed = false;
  bool _settings = false;
  bool _pending = false;
  bool _permissionMissing = false;
  bool _current = false;
  bool _foreground = true;
  int _request = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    InboxApi.changed.addListener(_incoming);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (_current == current) return;
    _current = current;
    _sync();
  }

  Future<void> _checkPermission() async {
    try {
      final missing = !await Permission.notification.isGranted;
      if (mounted) setState(() => _permissionMissing = missing);
    } catch (_) {
      // The inbox is also available without Android notification services.
    }
  }

  void _sync() {
    _timer?.cancel();
    if (!_current || !_foreground || _settings) return;
    _checkPermission();
    _incoming();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted || _settings) return;
      setState(() {});
      if (!_loading &&
          !_saving &&
          (!_scroll.hasClients || _scroll.offset <= 60)) {
        _load();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _incoming() {
    if (_saving || _settings || !_current || !_foreground) return;
    if (_scroll.hasClients && _scroll.offset > 60) {
      setState(() => _pending = true);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    InboxApi.changed.removeListener(_incoming);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (_saving) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await widget.api.page(
        unread: _onlyUnread,
        before: more ? _page?.next : null,
      );
      if (!mounted || request != _request) return;
      setState(() {
        if (!more) {
          _items.clear();
          _pending = false;
          _through = result.through;
        } else if (result.through > _through) {
          // Loading older messages must not acknowledge newly arrived ones.
          _pending = true;
        }
        _page = result;
        _loadedFilter = _onlyUnread;
        _items.addAll(result.items);
        _unread = result.unread;
      });
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _filter(bool unread) {
    if (_saving || unread == _onlyUnread) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _onlyUnread = unread;
      _items.clear();
    });
    _load();
  }

  Future<void> _mark({InboxEntry? item, NoticeTarget? target}) async {
    if (_saving) return;
    final seen = target != null || item == null || !item.seen;
    final all = item == null;
    // Ignore any older GET that was in flight at the time of this action.
    _request++;
    setState(() {
      _loading = false;
      _saving = true;
    });
    var reload = false;
    try {
      if (all || item.seen != seen) {
        await widget.api.change(
          all
              ? 'all'
              : seen
              ? 'read'
              : 'unread',
          id: item?.id,
          through: all ? _through : null,
        );
        if (!mounted) return;
        setState(() {
          _unread = all ? 0 : (_unread + (seen ? -1 : 1)).clamp(0, 1 << 31);
          for (final entry in _items) {
            if (all || entry.id == item.id) entry.seen = seen;
          }
          if (_onlyUnread) _items.removeWhere((e) => e.seen);
        });
        reload = all || (_items.isEmpty && _unread > 0);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Lecture non synchronisée. Réessayez une fois en ligne.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (target != null && item?.event != null && _current) {
      widget.onEvent(item!.event!, target);
    } else if (reload) {
      await _load();
    }
  }

  String _group(DateTime time) {
    final today = DateUtils.dateOnly(DateTime.now());
    if (DateUtils.isSameDay(time, today)) return 'Aujourd’hui';
    if (DateUtils.isSameDay(time, DateUtils.addDaysToDate(today, -1))) {
      return 'Hier';
    }
    return DateFormat('d MMMM y', 'fr_FR').format(time);
  }

  void _settingsVisible(bool show) {
    setState(() => _settings = show);
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (_settings) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _settingsVisible(false);
        },
        child: AlertSettingsScreen(
          api: widget.api,
          initial: _page!,
          onPermissionGranted: widget.onPermissionGranted,
          onClose: () => _settingsVisible(false),
        ),
      );
    }
    final empty = _items.isEmpty;
    final now = DateTime.now();
    // A routine departure reminder must not hide a weather warning (or vice
    // versa). Changes to the outing still invalidate the earlier bulletin.
    final latest = <(int, bool), int>{};
    for (final item in _items.reversed) {
      final event = item.event;
      if (event == null) continue;
      latest[(event, item.category == 'weather')] = item.id;
      if (const {'changes', 'recap', 'registration'}.contains(item.category)) {
        latest[(event, true)] = item.id;
      }
    }
    bool current(InboxEntry item) =>
        latest[(item.event, item.category == 'weather')] == item.id;
    final first = nextRideAlert(_items.where(current), now);
    final ordered = first == null
        ? _items
        : [
            first,
            for (final item in _items)
              if (item != first) item,
          ];
    return Scaffold(
      backgroundColor: c.primary,
      appBar: AppBar(
        title: const FittedBox(child: Text('Notifications')),
        actions: [
          IconButton(
            tooltip: 'Réglages des alertes',
            onPressed: _page == null || _saving
                ? null
                : () => _settingsVisible(true),
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: c.primaryContainer,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: c.outline.withValues(alpha: .18),
                            ),
                          ),
                          child: Row(
                            children: [
                              for (final unread in [false, true])
                                Expanded(
                                  child: Semantics(
                                    selected: _onlyUnread == unread,
                                    button: true,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(22),
                                      onTap: () => _filter(unread),
                                      child: AnimatedContainer(
                                        duration:
                                            MediaQuery.disableAnimationsOf(
                                              context,
                                            )
                                            ? Duration.zero
                                            : const Duration(milliseconds: 220),
                                        curve: Curves.easeOutCubic,
                                        constraints: const BoxConstraints(
                                          minHeight: 48,
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: _onlyUnread == unread
                                              ? c.secondaryContainer
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            22,
                                          ),
                                        ),
                                        child: Text(
                                          unread
                                              ? 'À lire${_unread > 0 ? ' · $_unread' : ''}'
                                              : 'Toutes',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: _onlyUnread == unread
                                                ? c.secondary
                                                : c.outline,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Tout marquer comme lu',
                        onPressed:
                            _unread == 0 || _saving || _loading || _failed
                            ? null
                            : () => _mark(),
                        icon: const Icon(Icons.done_all_rounded),
                      ),
                    ],
                  ),
                ),
                if (!_failed &&
                    !_pending &&
                    _page?.push == true &&
                    _page?.settings['enabled'] != false &&
                    _permissionMissing)
                  TextButton.icon(
                    onPressed: _saving ? null : () => _settingsVisible(true),
                    icon: const Icon(Icons.notifications_off_outlined),
                    label: const Text('Activer les alertes Android'),
                  ),
                if (_failed || _pending)
                  TextButton.icon(
                    onPressed: () {
                      if (_scroll.hasClients) _scroll.jumpTo(0);
                      _load();
                    },
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      _failed
                          ? 'Actualisation impossible · Réessayer'
                          : 'Actualiser les notifications',
                    ),
                  ),
                Expanded(
                  child: _messages(
                    child: ListView.builder(
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _items.length + 1,
                      itemBuilder: (context, index) {
                        if (index == _items.length) {
                          if (_loading) {
                            return const Center(
                              child: Padding(
                                padding: EdgeInsets.all(32),
                                child: CircularProgressIndicator(),
                              ),
                            );
                          }
                          if (empty) return _empty(context);
                          if (_page?.next == null) {
                            return const SizedBox.shrink();
                          }
                          return TextButton.icon(
                            onPressed: _saving ? null : () => _load(more: true),
                            icon: const Icon(Icons.expand_more),
                            label: const Text('Voir les précédentes'),
                          );
                        }
                        final item = ordered[index];
                        final featured = item == first;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (featured)
                              const SizedBox(height: 8)
                            else if (index == 0 ||
                                ordered[index - 1] == first ||
                                !DateUtils.isSameDay(
                                  item.created,
                                  ordered[index - 1].created,
                                ))
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  4,
                                  16,
                                  0,
                                  12,
                                ),
                                child: Text(
                                  _group(item.created).toUpperCase(),
                                  style: TextStyle(
                                    color: c.secondary,
                                    fontSize: 12,
                                    letterSpacing: 1.4,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            NoticeCard(
                              key: ValueKey(item.id),
                              item: item,
                              now: now,
                              featured: featured,
                              superseded: item.event != null && !current(item),
                              onToggle: () => _mark(item: item),
                              onOpen: (target) =>
                                  _mark(item: item, target: target),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Reveal the first page and completed filter changes only. Polling, marking
  // as read and appending an older page leave the current viewport still.
  Widget _messages({required Widget child}) => ContentReveal(
    ready: _loadedFilter == _onlyUnread || _failed,
    revision: _loadedFilter,
    child: RefreshIndicator(
      color: Theme.of(context).colorScheme.secondary,
      onRefresh: _load,
      child: child,
    ),
  );

  Widget _empty(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 88, 16, 0),
      child: Column(
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: theme.colorScheme.secondaryContainer,
            child: Icon(
              _failed
                  ? Icons.cloud_off_rounded
                  : Icons.notifications_none_rounded,
              size: 34,
              color: theme.colorScheme.secondary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _failed
                ? 'Notifications indisponibles'
                : _onlyUnread
                ? 'Tout est lu'
                : 'Rien pour le moment',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            _failed
                ? 'Vérifiez votre connexion pour retrouver vos messages.'
                : _onlyUnread
                ? 'Retrouvez les messages déjà lus dans « Toutes ».'
                : 'Les nouvelles sorties, vos inscriptions et vos rappels apparaîtront ici.',
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.outline),
          ),
        ],
      ),
    );
  }
}
