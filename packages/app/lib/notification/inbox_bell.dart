import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'background/notification_nav_intent.dart';
import 'bloc/notification_bloc.dart'
    show NotificationBloc, StartNotificationService;
import 'inbox.dart';
import 'inbox_screen.dart';
import 'permission.dart';

Future<void> showInbox(BuildContext context) async {
  final auth = context.read<AuthBloc>();
  final session = auth.state.authSession;
  if (session == null) return;
  final service = context.read<NotificationBloc>();
  final api = InboxApi(context.read<DioClient>().dio, session.key);
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (context) => BlocBuilder<AuthBloc, AuthState>(
        bloc: auth,
        builder: (context, state) {
          if (state.authSession?.key != session.key) {
            return const Scaffold(body: SafeArea(child: BackButton()));
          }
          return InboxScreen(
            api: api,
            onPermissionGranted: () {
              if (auth.state.authSession?.key == session.key) {
                NotificationAccess.check();
                service.add(StartNotificationService(session));
              }
            },
            onEvent: (event, target, opened) {
              if (auth.state.authSession?.key != session.key) return;
              // Details are pushed above the inbox. Back restores this exact
              // filter, including older pages and the current scroll offset.
              NotificationNavIntent.push(
                event,
                target: target,
                opening: NoticeOpen(session.key, opened),
              );
            },
          );
        },
      ),
    ),
  );
}

class InboxBell extends StatelessWidget {
  const InboxBell({super.key, required this.leading});
  final bool leading;

  @override
  Widget build(BuildContext context) {
    final key = context.select<AuthBloc, SessionKey?>(
      (b) => b.state.authSession?.key,
    );
    if (key == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(left: leading ? 8 : 0, right: leading ? 0 : 8),
      child: SizedBox.square(
        dimension: 48,
        child: _Bell(
          key: ValueKey(key),
          api: InboxApi(context.read<DioClient>().dio, key),
        ),
      ),
    );
  }
}

class _Bell extends StatefulWidget {
  const _Bell({super.key, required this.api});
  final InboxApi api;
  @override
  State<_Bell> createState() => _BellState();
}

class _BellState extends State<_Bell> with WidgetsBindingObserver {
  int _count = 0;
  int _request = 0;
  Timer? _timer;
  bool _current = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    InboxApi.changed.addListener(_refresh);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (_current == current) return;
    _current = current;
    _sync();
  }

  void _sync() {
    _timer?.cancel();
    if (!_current || !_foreground) return;
    _refresh();
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  Future<void> _refresh() async {
    if (!_current || !_foreground) return;
    final request = ++_request;
    try {
      final result = await widget.api.page(summary: true);
      if (mounted && request == _request && _count != result.unread) {
        setState(() => _count = result.unread);
      }
    } catch (_) {
      // Keep the last known count when riding offline.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    InboxApi.changed.removeListener(_refresh);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      tooltip: _count == 0 ? 'Notifications' : 'Notifications · $_count à lire',
      onPressed: () => showInbox(context),
      icon: Badge.count(
        isLabelVisible: _count > 0,
        count: _count,
        maxCount: 99,
        backgroundColor: c.copper,
        textColor: c.onCopper,
        child: Icon(
          _count == 0
              ? Icons.notifications_outlined
              : Icons.notifications_active_rounded,
        ),
      ),
    );
  }
}
