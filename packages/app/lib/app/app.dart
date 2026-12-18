/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/guards/auth_stream.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/notification/background/notification_nav_intent.dart';

import 'app_router.gr.dart';

import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_event.dart';
import 'package:hollybike/positions/background/tracking_nav_intent.dart';
import 'package:hollybike/theme/bloc/theme_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

class App extends StatefulWidget {
  final AuthPersistence authPersistence;

  const App({super.key, required this.authPersistence});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  late final AppRouter appRouter;
  late final AuthStream authChangeNotifier;
  late final EventRepository _eventRepository;
  StreamSubscription<int>? _navSubscription;
  StreamSubscription<int?>? _notificationNavSubscription;
  AuthSession? _lastAuthSession;

  @override
  void initState() {
    super.initState();

    initializeDateFormatting("fr_FR")
        .then((value) => Intl.defaultLocale = "fr_FR");

    MapboxOptions.setAccessToken(
      const String.fromEnvironment('PUBLIC_ACCESS_TOKEN'),
    );

    appRouter = AppRouter(authPersistence: widget.authPersistence);
    authChangeNotifier = AuthStream(context.read<AuthBloc>());
    WidgetsBinding.instance.addObserver(this);

    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.edgeToEdge,
      overlays: [SystemUiOverlay.top],
    );

    _eventRepository = RepositoryProvider.of<EventRepository>(context);
    _lastAuthSession = context.read<AuthBloc>().state.authSession;

    // Warm-start: navigate whenever the tracking notification is tapped while
    // the app is already running.
    _navSubscription = TrackingNavIntent.stream.listen(
      _navigateToTrackingEvent,
    );
    _notificationNavSubscription = NotificationNavIntent.stream.listen(
      _navigateFromNotification,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _lastAuthSession != null) {
      unawaited(widget.authPersistence.refreshIfNeeded());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    authChangeNotifier.dispose();
    _navSubscription?.cancel();
    _notificationNavSubscription?.cancel();
    super.dispose();
  }

  Future<void> _navigateToTrackingEvent(int eventId) async {
    try {
      final details = await _eventRepository.fetchEventDetails(eventId);
      appRouter.navigate(
        EventDetailsRoute(event: details.event.toMinimalEvent()),
      );
    } catch (_) {
      // Best effort — if the fetch fails, the user stays on the current screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (_, state) =>
          state is AuthConnected || state is AuthDisconnected,
      listener: (context, state) {
        final previousSession = _lastAuthSession;
        final currentSession = state.authSession;

        final disconnected = currentSession == null;
        final switchedAccount =
            previousSession != null &&
            currentSession != null &&
            _sessionIdentity(previousSession) !=
                _sessionIdentity(currentSession);

        if (disconnected) {
          _stopAllBackgroundServices(context);
          _lastAuthSession = currentSession;
          return;
        }

        if (switchedAccount) {
          _stopAllBackgroundServices(context);
          context.read<NotificationBloc>().add(
            StartNotificationService(currentSession),
          );
          _lastAuthSession = currentSession;
          return;
        }

        if (previousSession == null) {
          unawaited(widget.authPersistence.refreshIfNeeded());
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) TrackingNavIntent.checkPendingNavIntent();
          });
          context.read<NotificationBloc>().add(
            StartNotificationService(currentSession),
          );
        }

        _lastAuthSession = currentSession;
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        buildWhen: (previous, current) =>
            previous is AuthInitial ||
            previous is AuthStorageUnavailable ||
            current is AuthInitial ||
            current is AuthStorageUnavailable,
        builder: (context, auth) {
          if (auth is AuthInitial || auth is AuthStorageUnavailable) {
            return MaterialApp(
              theme: HollyTheme.light,
              darkTheme: HollyTheme.dark,
              themeMode: context.watch<ThemeBloc>().state,
              home: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: auth is AuthInitial
                        ? const CircularProgressIndicator()
                        : Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Impossible de lire la session sur cet appareil. Déverrouillez-le et réessayez.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: () => context.read<AuthBloc>().add(
                                    AuthRestore(),
                                  ),
                                  child: const Text('Réessayer'),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            );
          }
          return _router();
        },
      ),
    );
  }

  Widget _router() => BlocBuilder<ThemeBloc, ThemeMode>(
    builder: (context, mode) => MaterialApp.router(
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('fr', 'FR')],
      title: 'HollyBike',
      theme: HollyTheme.light,
      darkTheme: HollyTheme.dark,
      themeMode: mode,
      themeAnimationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      routerConfig: appRouter.config(reevaluateListenable: authChangeNotifier),
      builder: (context, child) {
        final icons = Theme.of(context).brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            systemNavigationBarContrastEnforced: false,
            systemStatusBarContrastEnforced: false,
            systemNavigationBarIconBrightness: icons,
            statusBarIconBrightness: icons,
          ),
          child: child!,
        );
      },
    ),
  );

  Future<void> _navigateFromNotification(int? eventId) async {
    if (eventId == null) {
      appRouter.navigate(const EventsRoute());
      return;
    }
    await _navigateToTrackingEvent(eventId);
  }

  void _stopAllBackgroundServices(BuildContext context) {
    context.read<NotificationBloc>().add(StopNotificationService());
    context.read<MyPositionBloc>().add(DisableSendPositions());
  }

  String _sessionIdentity(AuthSession session) =>
      '${session.host}|${session.email}';
}
