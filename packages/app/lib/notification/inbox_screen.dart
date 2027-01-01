import 'dart:async';

import 'package:hollybike/event/widgets/events_list/list_retry_tile.dart';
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
  final void Function(int, NoticeTarget, VoidCallback) onEvent;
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
  // Null represents the "mark everything" operation. Independent messages
  // can be opened while the receipt for another one is still in flight.
  final _writes = <int?>{};
  bool get _saving => _writes.isNotEmpty;
  bool _readFailed = false;
  bool _failed = false;
  bool _moreFailed = false;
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
    if (!_scroll.hasClients || _scroll.offset <= 0) {
      _load();
    } else if (_offers?.isNotEmpty == true) {
      _refreshOffers();
    }
    if (_readFailed) _reportFailure();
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
    if (_saving || _settings) return;
    if (_scroll.hasClients && _scroll.offset > 0) {
      setState(() => _pending = true);
      // Keep the list at the current position. An offer may have been
      // accepted or declined on another device while reading an older item.
      if (_current && _foreground && _offers?.isNotEmpty == true) {
        _refreshOffers();
      }
    } else if (_current && _foreground) {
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

  List<PendingOffer>? _offers;

  Future<void> _refreshOffers() async {
    final request = _request;
    try {
      final result = await widget.api.page();
      if (mounted && request == _request) {
        setState(() => _offers = result.offers);
      }
    } catch (_) {
      // Keep the last deadlines visible when returning without a connection.
    }
  }

  Future<void> _load({bool more = false}) async {
    if (_saving || (more && (_loading || _page?.next == null))) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
      _moreFailed = false;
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
        _offers = result.offers;
        _loadedFilter = _onlyUnread;
        _items.addAll(result.items);
        _unread = result.unread;
      });
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _moreFailed = more;
          _failed = !more;
        });
      }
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
      // A cursor and its watermark only apply to the page that produced them.
      _page = null;
      _through = 0;
      _pending = false;
    });
    _load();
  }

  void _open(InboxEntry item, NoticeTarget target) {
    if (!_current) return;
    final event = item.event;
    void opened() {
      if (!mounted) return;
      final current = _items.where((entry) => entry.id == item.id).firstOrNull;
      if (current != null && !current.seen) unawaited(_mark(item: current));
    }

    if (event == null) {
      opened();
    } else {
      widget.onEvent(event, target, opened);
    }
  }

  void _reportFailure() {
    // Don't show the inbox's snackbar on top of the ride or weather screen.
    _readFailed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_current || !_foreground || !_readFailed) return;
      _readFailed = false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Lecture non synchronisée. Réessayez une fois en ligne.',
          ),
        ),
      );
    });
  }

  Future<void> _mark({InboxEntry? item}) async {
    final all = item == null;
    if ((all && _saving) ||
        _writes.contains(null) ||
        _writes.contains(item?.id)) {
      return;
    }
    final seen = all || !item.seen;
    // Ignore any older GET that was in flight at the time of this action.
    _request++;
    setState(() {
      _loading = false;
      _writes.add(item?.id);
    });
    var reload = false;
    try {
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
    } catch (_) {
      if (mounted) _reportFailure();
    } finally {
      if (mounted) setState(() => _writes.remove(item?.id));
    }
    if (reload && _current && _foreground) await _load();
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
      return AlertSettingsScreen(
        key: ValueKey(_page == null),
        api: widget.api,
        initial: _page,
        onPermissionGranted: widget.onPermissionGranted,
        onClose: () => _settingsVisible(false),
      );
    }
    final now = DateTime.now();
    final offers =
        _offers?.where((offer) => offer.due.isAfter(now)).toList() ?? [];
    final matches = {
      for (final offer in offers)
        offer: _items.where(offer.matches).firstOrNull,
    };
    final ordered = rideNotices(
      _items.where((item) => !matches.containsValue(item)).toList(),
      now,
      currentOffers: _offers,
    );
    final empty = _items.isEmpty && offers.isEmpty;
    return Scaffold(
      backgroundColor: c.primary,
      appBar: AppBar(
        title: const FittedBox(child: Text('Notifications')),
        actions: [
          IconButton(
            tooltip: 'Réglages des alertes',
            onPressed: _saving ? null : () => _settingsVisible(true),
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
                                      onTap: _saving
                                          ? null
                                          : () => _filter(unread),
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
                      itemCount: offers.length + ordered.length + 1,
                      itemBuilder: (context, row) {
                        final index = row - offers.length;
                        if (index < 0) {
                          final offer = offers[row];
                          final entry = matches[offer];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (row == 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    'Réponse attendue',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(color: c.secondary),
                                  ),
                                ),
                              if (entry != null)
                                NoticeCard(
                                  key: ValueKey(entry.id),
                                  item: entry,
                                  now: now,
                                  featured: true,
                                  onToggle: (item) => _mark(item: item),
                                  onOpen: _open,
                                )
                              else
                                Card(
                                  child: ListTile(
                                    leading: Icon(
                                      Icons.event_seat_outlined,
                                      color: c.secondary,
                                    ),
                                    title: Text(offer.title),
                                    subtitle: Text(
                                      'Confirmer avant le ${DateFormat("d MMM · HH:mm", "fr_FR").format(offer.due)}',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () => widget.onEvent(
                                      offer.event,
                                      NoticeTarget.registration,
                                      () {},
                                    ),
                                  ),
                                ),
                            ],
                          );
                        }
                        if (index == ordered.length) {
                          if (_moreFailed) {
                            return ListRetryTile(
                              message:
                                  'Notifications précédentes indisponibles',
                              onRetry: _saving ? null : () => _load(more: true),
                            );
                          }
                          if (_loading) {
                            return const Center(
                              child: Padding(
                                padding: EdgeInsets.all(32),
                                child: CircularProgressIndicator(
                                  semanticsLabel:
                                      'Chargement des notifications',
                                ),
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
                        final notice = ordered[index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (notice.featured)
                              const SizedBox(height: 8)
                            else if (index == 0 ||
                                ordered[index - 1].featured ||
                                !DateUtils.isSameDay(
                                  notice.created,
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
                                  _group(notice.created).toUpperCase(),
                                  style: TextStyle(
                                    color: c.secondary,
                                    fontSize: 12,
                                    letterSpacing: 1.4,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            NoticeCard(
                              key: ValueKey(notice.item.id),
                              item: notice.item,
                              reminder: notice.reminder,
                              now: now,
                              featured: notice.featured,
                              superseded: notice.superseded,
                              onToggle: (item) => _mark(item: item),
                              onOpen: _open,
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
