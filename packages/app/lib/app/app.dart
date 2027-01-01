/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:hollybike/association/club_appearance_cache.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';

import 'package:material_ui/material_ui.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/event/screens/event_details_screen.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/guards/auth_stream.dart';
import 'package:hollybike/auth/widgets/session_recovery.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/notification/background/notification_nav_intent.dart';
import 'package:hollybike/notification/inbox_bell.dart';
import 'package:hollybike/notification/permission.dart';

import 'app_router.gr.dart';
import 'app_links.dart';

import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_event.dart';
import 'package:hollybike/positions/background/tracking_nav_intent.dart';
import 'package:hollybike/theme/bloc/theme_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

class App extends StatefulWidget {
  final AuthPersistence authPersistence;

  const App({super.key, required this.authPersistence});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  late final AppRouter appRouter;
  late final AppLinks _links;
  late final _routerConfig = appRouter.config(
    reevaluateListenable: authChangeNotifier,
    navigatorObservers: () => [_links],
  );
  late final AuthStream authChangeNotifier;
  late final EventRepository _eventRepository;
  StreamSubscription<int>? _navSubscription;
  StreamSubscription<LocalRecordingTap>? _recordingSubscription;
  final _recordingTaps = <LocalRecordingTap>{};
  StreamSubscription<NoticeDestination>? _notificationNavSubscription;
  StreamSubscription<SavedDestination>? _savedSubscription;
  AuthSession? _lastAuthSession;

  @override
  void initState() {
    super.initState();

    initializeDateFormatting("fr_FR")
        .then((value) => Intl.defaultLocale = "fr_FR");

    appRouter = AppRouter(authPersistence: widget.authPersistence);
    _links = AppLinks(appRouter, context.read<AuthBloc>())..start();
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
    _recordingSubscription = TrackingNavIntent.local.listen((tap) async {
      final nav = appRouter.navigatorKey.currentState?.overlay?.context;
      if (nav == null || !nav.mounted || !_recordingTaps.add(tap)) return;
      try {
        await openRecordingNotification(nav, tap);
      } finally {
        _recordingTaps.remove(tap);
      }
    });
    _notificationNavSubscription = NotificationNavIntent.stream.listen(
      _navigateFromNotification,
    );
    _savedSubscription = NotificationNavIntent.saved.listen(_openSaved);
    final session = _lastAuthSession;
    if (session != null) {
      _restoreRide(session.key);
      context.read<NotificationBloc>().add(StartNotificationService(session));
    }
  }

  void _restoreRide(SessionKey session) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _lastAuthSession?.key != session) return;
      TrackingNavIntent.checkPendingNavIntent();
      final nav = appRouter.navigatorKey.currentState?.overlay?.context;
      if (nav != null && nav.mounted) unawaited(restoreGuidance(nav));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _lastAuthSession != null) {
      NotificationAccess.check();
      unawaited(widget.authPersistence.refreshIfNeeded());
      unawaited(
        context.read<NotificationBloc>().notifications.reconcileRecaps(),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links.dispose();
    authChangeNotifier.dispose();
    _navSubscription?.cancel();
    _recordingSubscription?.cancel();
    _notificationNavSubscription?.cancel();
    _savedSubscription?.cancel();
    super.dispose();
  }

  Future<void> _navigateToTrackingEvent(int eventId) async {
    final nav = appRouter.navigatorKey.currentState?.overlay?.context;
    if (nav == null || !nav.mounted) return;
    final library = nav.read<OfflineLibrary?>();
    final session = _lastAuthSession?.key;
    if (session == null) return;
    bool valid() =>
        mounted &&
        nav.mounted &&
        session == _lastAuthSession?.key &&
        library?.closed != true;
    final finish = TrackingNavIntent.wantsToFinish(eventId);
    if (library != null) {
      await library.initialized;
      if (!valid() || !nav.mounted) return;
      final log = library.sharedDraft(eventId);
      if (finish && log != null) {
        final owner = TrackingNavIntent.consumePendingTerminate(eventId);
        if (owner == null ||
            !await TrackingNavIntent.canFinish(eventId, owner) ||
            !valid() ||
            !nav.mounted) {
          return;
        }
        final ok = await showGlassConfirmationDialog(
          context: nav,
          title: 'Terminer mon trajet',
          message: 'Le partage s’arrêtera. Votre trajet sera synchronisé dès que possible.',
          cancelLabel: 'Annuler',
          confirmLabel: 'Terminer',
        );
        if (ok == true &&
            await TrackingNavIntent.canFinish(eventId, owner) &&
            valid() &&
            nav.mounted &&
            identical(library.sharedDraft(eventId), log)) {
          await finishJournal(nav, eventId, log.step);
        }
        return;
      }
    }
    try {
      final details = await _eventRepository
          .fetchEventDetails(eventId)
          .timeout(const Duration(seconds: 4));
      if (!valid() || !nav.mounted) return;
      final route = EventDetailsRoute(
        event: details.event.toMinimalEvent(),
        landing: finish ? EventLanding.info : EventLanding.ride,
      );
      appRouter.navigate(route);
    } catch (_) {
      if (!valid() || !nav.mounted) return;
      if (finish) TrackingNavIntent.consumePendingTerminate(eventId);
      if (library != null &&
          (library.packs.containsKey(eventId) ||
              library.recordings.any((r) => r.event == eventId))) {
        await library.reloadLive();
        if (valid() && nav.mounted) openOffline(nav, library, eventId);
      } else {
        ScaffoldMessenger.maybeOf(nav)?.showSnackBar(
          SnackBar(
            content: const Text('Sortie indisponible. Vérifiez la connexion.'),
            action: SnackBarAction(
              label: 'Réessayer',
              onPressed: () {
                if (valid()) _navigateToTrackingEvent(eventId);
              },
            ),
          ),
        );
      }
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
        _links.sessionChanged(previousSession, currentSession);

        final disconnected = currentSession == null;
        final switchedAccount =
            previousSession != null &&
            currentSession != null &&
            previousSession.key != currentSession.key;

        if (disconnected) {
          if (previousSession != null) {
            unawaited(
              context.read<ClubAppearanceCache?>()?.save(
                previousSession.key,
                null,
              ),
            );
          }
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
          _restoreRide(currentSession.key);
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
                    child: auth is AuthStorageUnavailable
                        ? SessionRecovery(canReconnect: auth.canReconnect)
                        : const CircularProgressIndicator(),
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
    builder: (context, mode) {
      final key = context.select<AuthBloc, SessionKey?>(
        (bloc) => bloc.state.authSession?.key,
      );
      final club =
          context.select<ProfileBloc, Association?>(
            (bloc) => clubForSession(bloc.state, key),
          ) ??
          context.read<ClubAppearanceCache?>()?.read(key);
      final light = HollyTheme.forClub(Brightness.light, club);
      final dark = HollyTheme.forClub(Brightness.dark, club);
      return MaterialApp.router(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('fr', 'FR')],
        title: club?.name ?? 'HollyBike',
        theme: light,
        darkTheme: dark,
        themeMode: mode,
        // Interpolating a club palette would generate a new cached route
        // thumbnail and a new map style for every frame of the transition.
        themeAnimationDuration:
            light.colorScheme.isClub ||
                dark.colorScheme.isClub ||
                MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        routerConfig: _routerConfig,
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
            child: ClubScope(
              club: club,
              child: OfflineScope(child: child!),
            ),
          );
        },
      );
    },
  );

  Future<void> _openSaved(SavedDestination destination) async {
    if (!mounted || destination.session != _lastAuthSession?.key) return;
    if (appRouter.navigatorKey.currentState?.overlay == null) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || destination.session != _lastAuthSession?.key) return;
    final nav = appRouter.navigatorKey.currentState?.overlay?.context;
    if (nav == null || !nav.mounted) return;
    final library = nav.read<OfflineLibrary?>();
    if (library == null || library.session != destination.session) return;
    await library.initialized;
    if (!mounted ||
        !nav.mounted ||
        library.closed ||
        _lastAuthSession?.key != destination.session) {
      return;
    }
    final event = destination.event;
    if (event != null) {
      if (library.recordings.any((log) => log.pending && log.event == event)) {
        await openOffline(nav, library, event);
      } else {
        // The details route refreshes membership before displaying club data.
        await _navigateFromNotification((
          event: event,
          target: NoticeTarget.info,
          opening: null,
        ));
      }
      return;
    }
    final ride = library.soloRides
        .where(
          (r) =>
              r.saved != destination.paused &&
              (!destination.paused || library.active == null) &&
              r.owner == library.personalOwner &&
              r.owner == destination.owner &&
              r.id == destination.solo,
        )
        .firstOrNull;
    if (ride != null) await openPersonal(nav, ride: ride);
  }

  Future<void> _navigateFromNotification(NoticeDestination destination) async {
    final eventId = destination.event;
    final opening = destination.opening;
    if (opening != null && opening.owner != _lastAuthSession?.key) return;
    if (eventId == null) {
      final nav = appRouter.navigatorKey.currentState?.overlay?.context;
      if (nav != null && nav.mounted) await showInbox(nav);
      return;
    }
    if (!mounted || _lastAuthSession == null) return;
    // The inbox and verified Android receipts both resolve to an event id.
    // Keep Back on the originating screen and perform one refresh in the route.
    appRouter.push(
      EventDetailsRoute(
        key: opening,
        event: null,
        notificationEventId: eventId,
        animate: false,
        landing: switch (destination.target) {
          NoticeTarget.registration => EventLanding.registration,
          NoticeTarget.welcome => EventLanding.welcome,
          NoticeTarget.saddles => EventLanding.saddles,
          NoticeTarget.info => EventLanding.info,
          NoticeTarget.weather => EventLanding.weather,
          NoticeTarget.radar => EventLanding.radar,
          NoticeTarget.map => EventLanding.map,
          NoticeTarget.group => EventLanding.group,
          NoticeTarget.photos => EventLanding.photos,
        },
      ),
    );
  }

  void _stopAllBackgroundServices(BuildContext context) {
    context.read<NotificationBloc>().add(StopNotificationService());
    context.read<MyPositionBloc>().add(DisableSendPositions.sessionEnded());
  }
}
