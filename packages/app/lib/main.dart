/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:hollybike/notification/background/app_notifications.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:hollybike/app/app.dart';
import 'package:hollybike/association/club_appearance_cache.dart';
import 'package:hollybike/auto/auto_planner.dart';
import 'package:hollybike/auth/services/auth_api.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/services/auth_repository.dart';
import 'package:hollybike/auth/services/auth_session_repository.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_event.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/services/profile_api.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/search/bloc/search_bloc.dart';
import 'package:hollybike/search/bloc/search_event.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:hollybike/theme/bloc/theme_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hollybike/user_journey/services/user_journey_api.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:provider/provider.dart';

import 'event/services/event/event_api.dart';
import 'event/services/event/event_repository.dart';
import 'event/services/participation/event_participation_api.dart';
import 'event/services/participation/event_participation_repository.dart';
import 'image/services/image_api.dart';
import 'journey/service/journey_api.dart';
import 'journey/service/journey_repository.dart';

import 'package:flutter_displaymode/flutter_displaymode.dart';

import 'positions/background/background_location_facade.dart';
import 'positions/background/tracking_nav_intent.dart';
import 'notification/background/notif_facade.dart';

import 'positions/background/location_background_runner.dart';

Future<void> infiniteDelay() async {
  final completer = Completer<void>();
  return completer.future;
}

void main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();

  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(showBackgroundPush);

  FlutterNativeSplash.remove();

  TrackingNavIntent.initialize();

  SharedPreferences? preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } catch (_) {
    // Appearance defaults to the system preference when storage is unavailable.
  }
  runApp(MyApp(preferences: preferences));
}

class MyApp extends StatefulWidget {
  final SharedPreferences? preferences;
  const MyApp({super.key, this.preferences});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      setHighRefreshRate();
    });
  }

  Future<void> setHighRefreshRate() async {
    try {
      await FlutterDisplayMode.setHighRefreshRate();
    } on PlatformException catch (_) {
      // Not supported
    }
  }

  @override
  Widget build(BuildContext context) {
    return Provider(
      create: (context) => AuthPersistence(),
      child: MultiProvider(
        providers: [
          Provider(create: (_) => ClubAppearanceCache(widget.preferences)),
          Provider(
            create:
                (context) => DioClient(
                  authPersistence: Provider.of<AuthPersistence>(
                    context,
                    listen: false,
                  ),
                ),
          ),
          Provider(
            create:
                (context) => Downloader(
                  authPersistence: Provider.of<AuthPersistence>(
                    context,
                    listen: false,
                  ),
                ),
          ),
        ],
        child: Builder(
          builder: (context) {
            return MultiRepositoryProvider(
              providers: [
                RepositoryProvider(
                  create:
                      (context) => AuthRepository(
                        authApi: AuthApi(),
                        authPersistence: Provider.of<AuthPersistence>(
                          context,
                          listen: false,
                        ),
                      ),
                ),
                RepositoryProvider(
                  create:
                      (context) => EventRepository(
                        eventApi: EventApi(
                          client: RepositoryProvider.of<DioClient>(context),
                          downloader: RepositoryProvider.of<Downloader>(
                            context,
                          ),
                        ),
                      ),
                ),
                RepositoryProvider(
                  create:
                      (context) => EventParticipationRepository(
                        eventParticipationsApi: EventParticipationsApi(
                          client: RepositoryProvider.of<DioClient>(context),
                        ),
                      ),
                ),
                RepositoryProvider(
                  create: (context) => AuthSessionRepository(),
                ),
                RepositoryProvider(
                  create:
                      (context) => ProfileRepository(
                        appearance: context.read<ClubAppearanceCache>(),
                        authPersistence: Provider.of<AuthPersistence>(
                          context,
                          listen: false,
                        ),
                        profileApi: ProfileApi(
                          client: RepositoryProvider.of<DioClient>(context),
                          authPersistence: Provider.of<AuthPersistence>(
                            context,
                            listen: false,
                          ),
                        ),
                      ),
                ),
                RepositoryProvider(
                  create:
                      (context) => ImageRepository(
                        imageApi: ImageApi(
                          client: RepositoryProvider.of<DioClient>(context),
                          downloader: RepositoryProvider.of<Downloader>(
                            context,
                          ),
                        ),
                      ),
                ),
                RepositoryProvider(
                  create:
                      (context) => JourneyRepository(
                        journeyApi: JourneyApi(
                          client: RepositoryProvider.of<DioClient>(context),
                        ),
                      ),
                ),
                RepositoryProvider(
                  create:
                      (context) => UserJourneyRepository(
                        userJourneyApi: UserJourneyApi(
                          client: RepositoryProvider.of<DioClient>(context),
                          downloader: RepositoryProvider.of<Downloader>(
                            context,
                          ),
                        ),
                      ),
                ),
              ],
              child: MultiBlocProvider(
                providers: [
                  BlocProvider<AuthBloc>(
                    create:
                        (context) => AuthBloc(
                          authRepository: RepositoryProvider.of<AuthRepository>(
                            context,
                          ),
                          authSessionRepository:
                              RepositoryProvider.of<AuthSessionRepository>(
                                context,
                              ),
                          profileRepository:
                              RepositoryProvider.of<ProfileRepository>(context),
                        ),
                  ),
                  BlocProvider<NotificationBloc>(
                    create:
                        (context) => NotificationBloc(
                          notifications: RealtimeNotificationsFacade(),
                        ),
                  ),
                  BlocProvider<ThemeBloc>(
                    create: (context) => ThemeBloc(widget.preferences),
                  ),
                  BlocProvider<ProfileBloc>(
                    lazy: false,
                    create:
                        (context) =>
                            ProfileBloc(
                                authSessionRepository: RepositoryProvider.of<
                                  AuthSessionRepository
                                >(context),
                                profileRepository:
                                    RepositoryProvider.of<ProfileRepository>(
                                      context,
                                    ),
                              )
                              ..add(SubscribeToCurrentSessionChange())
                              ..add(SubscribeToInvalidatedProfiles()),
                  ),
                  BlocProvider<SearchBloc>(
                    create:
                        (context) => SearchBloc(
                          eventRepository:
                              RepositoryProvider.of<EventRepository>(context),
                          profileRepository:
                              RepositoryProvider.of<ProfileRepository>(context),
                        )..add(SubscribeToEventsSearch()),
                  ),
                  BlocProvider<MyPositionBloc>(
                    create:
                        (context) => MyPositionBloc(
                          eventRepository:
                              RepositoryProvider.of<EventRepository>(context),
                          locationFacade: BackgroundLocationFacade(),
                          authPersistence: Provider.of<AuthPersistence>(
                            context,
                            listen: false,
                          ),
                        )..add(SubscribeToMyPositionUpdates()),
                  ),
                ],
                child: App(
                  authPersistence: Provider.of<AuthPersistence>(
                    context,
                    listen: false,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

@pragma('vm:entry-point')
Future<void> locationServiceMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final service = LocationBackgroundRunner();
  await service.initialize();
}

@pragma('vm:entry-point')
Future<void> autoPlannerMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AutoPlanner.start();
}
