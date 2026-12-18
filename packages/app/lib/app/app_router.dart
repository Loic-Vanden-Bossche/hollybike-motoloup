/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/app/route_motion.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/guards/auth_guard.dart';
import 'package:hollybike/event/widgets/event_cover.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';

@AutoRouterConfig()
class AppRouter extends RootStackRouter {
  final AuthPersistence authPersistence;

  AppRouter({required this.authPersistence});

  @override
  List<AutoRoute> get routes => [
    CustomRoute(
      initial: true,
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: EventsRoute.page,
      path: '/events',
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 150),
      transitionsBuilder: tabTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: EventDetailsRoute.page,
      path: '/event-details',
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 240),
      transitionsBuilder: eventDetailsTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: EventParticipationsRoute.page,
      path: '/event-participations',
      duration: pageEnter,
      reverseDuration: pageExit,
      transitionsBuilder: pageTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: EventCandidatesRoute.page,
      path: '/event-candidates',
      duration: pageEnter,
      reverseDuration: pageExit,
      transitionsBuilder: pageTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: ImageGalleryViewRoute.page,
      path: '/image-view',
      opaque: false,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 150),
      transitionsBuilder: tabTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: ImportGpxToolRoute.page,
      path: '/import-gpx-tool',
      duration: pageEnter,
      reverseDuration: pageExit,
      transitionsBuilder: pageTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: MeRoute.page,
      path: '/me',
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 150),
      transitionsBuilder: tabTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: ProfileRoute.page,
      path: '/profile/:id',
      duration: pageEnter,
      reverseDuration: pageExit,
      transitionsBuilder: pageTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: SearchRoute.page,
      path: '/search',
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 150),
      transitionsBuilder: tabTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: UserJourneyMapRoute.page,
      path: '/user-journey-map',
      duration: const Duration(milliseconds: 240),
      reverseDuration: const Duration(milliseconds: 190),
      transitionsBuilder: mapTransition,
    ),
    CustomRoute(
      guards: [AuthGuard(authPersistence: authPersistence)],
      page: EditProfileRoute.page,
      path: '/edit-profile',
      duration: pageEnter,
      reverseDuration: pageExit,
      transitionsBuilder: pageTransition,
    ),
    CustomRoute(
      page: LoginRoute.page,
      path: '/login',
      duration: pageEnter,
      reverseDuration: pageExit,
      transitionsBuilder: pageTransition,
    ),
    CustomRoute(
      page: SignupRoute.page,
      path: '/invite',
      duration: pageEnter,
      reverseDuration: pageExit,
      transitionsBuilder: pageTransition,
    ),
    CustomRoute(
      page: LoadingRoute.page,
      path: '/load',
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 150),
      transitionsBuilder: tabTransition,
    ),
    RedirectRoute(path: '*', redirectTo: '/events'),
  ];
}
