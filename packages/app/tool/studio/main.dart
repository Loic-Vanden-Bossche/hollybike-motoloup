// Dedicated debug entry point, never imported from lib/.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/image/services/image_repository.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/roadbook/roadbook_screen.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/user_journey/screens/user_journey_map.dart';
import 'package:hollybike/weather/widgets/route_weather_screen.dart';
import 'package:path_provider/path_provider.dart';

import 'pass.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/screens/events_screen.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/services/participation/event_participation_repository.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/bar/glass_tab_bar.dart';
import 'package:hollybike/solo/solo_page.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user_journey/services/user_journey_repository.dart';
import 'package:hollybike/user_journey/widgets/user_journey_modal.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'fixtures.dart';

class _Auth extends ReadOnly implements AuthBloc {
  @override
  final state = AuthConnected(authSession: account);
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

class _Profile extends ReadOnly implements ProfileBloc {
  @override
  final state = InitialProfileState();
  @override
  Stream<ProfileState> get stream => const Stream.empty();
  @override
  ProfileLoadEvent? get currentProfile => null;
}

class _Position extends ReadOnly implements MyPositionBloc {
  @override
  final state = const MyPositionState();
  @override
  Stream<MyPositionState> get stream => const Stream.empty();
}

class _Inbox extends ReadOnly implements NotificationBloc {
  @override
  final state = NotificationInitial();
  @override
  Stream<NotificationState> get stream => const Stream.empty();
}

final library = OfflineLibrary(
  api: (_, [payload]) => throw UnsupportedError('offline'),
  directory: () async => Directory.systemTemp.createTemp('club'),
  live: () async => false,
  session: account.key,
);
late final Pass reports;
late final Crew crew;
final liveKey = GlobalKey<RideMapState>();
bool liveReady = false;
double? positionMetres;
bool bends = false;

final theme = ValueNotifier(ThemeMode.dark);
final router = RootStackRouter.build(
  routes: [
    NamedRouteDef(
      name: 'EventsRoute',
      path: '/',
      builder: (context, _) => const EventsScreen().wrappedRoute(context),
    ),
  ],
);
NavigatorState get nav => router.navigatorKey.currentState!;
final gps = StreamController<Position>.broadcast();
int tick = 0;
Timer? driving;
DateTime get now => DateTime.now()
    .copyWith(
      hour: bends ? 11 : 10,
      minute: bends ? 4 : 36,
      second: 0,
      millisecond: 0,
      microsecond: 0,
    )
    .add(Duration(milliseconds: tick * 500));
void fix({bool parked = false}) {
  final m = positionMetres ?? reports.guideStart + tick * 5;
  final speed = parked
      ? 0.0
      : bends
      ? reports.speed[reports.index(m)].clamp(6.1, 14.0)
      : 10.0;
  final point = reports.route.point(m);
  final heading =
      reports.route.point(m - 5).heading(reports.route.point(m + 5)) % 360;
  gps.add(
    Position(
      longitude: point.x,
      latitude: point.y,
      timestamp: now,
      accuracy: 3,
      altitude: reports.altitude(m),
      altitudeAccuracy: 3,
      heading: heading,
      headingAccuracy: 1,
      speed: speed,
      speedAccuracy: 1,
    ),
  );
  if (liveReady) {
    crew.publish(0);
    unawaited(
      liveKey.currentState?.liveFix({
        'point': point.coordinates,
        'time': DateTime.now().millisecondsSinceEpoch,
        'accuracy': 3,
        'speed': speed,
        'heading': heading,
      }),
    );
  }
}

Iterable<Element> elements(Element root) sync* {
  if (root.widget is Offstage && (root.widget as Offstage).offstage) return;
  yield root;
  final children = <Element>[];
  root.visitChildren(children.add);
  for (final child in children) {
    yield* elements(child);
  }
}

String? label(Element e) => switch (e.widget) {
  Text t => t.data ?? t.textSpan?.toPlainText(),
  Tooltip t => t.message,
  _ => null,
};

int pointer = 100;
void tap(String name) {
  final element = elements(WidgetsBinding.instance.rootElement!).lastWhere(
    (e) =>
        label(e) == name &&
        e.size != null &&
        (name != 'Garage' ||
            e.findAncestorWidgetOfExactType<GlassTabBar>() != null),
  );
  final box = element.findRenderObject()! as RenderBox;
  final center = box.localToGlobal(box.size.center(Offset.zero));
  final id = pointer++;
  GestureBinding.instance.handlePointerEvent(
    PointerDownEvent(pointer: id, position: center),
  );
  GestureBinding.instance.handlePointerEvent(
    PointerUpEvent(pointer: id, position: center),
  );
}

Future<void> action(String name) async {
  void push(Widget page) =>
      unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => page)));
  switch (name) {
    case 'night':
    case 'day':
      theme.value = name == 'night' ? ThemeMode.dark : ThemeMode.light;
    case 'home':
      driving?.cancel();
      liveReady = false;
      positionMetres = null;
      bends = false;
      nav.popUntil((r) => r.isFirst);
    case 'ride':
      push(SoloPage(library: library, owner: 1));
    case 'book':
      push(
        Scaffold(
          body: Center(child: PublishedRoadbook(url: reports.journey.file)),
        ),
      );
    case 'weather':
      push(
        RouteWeatherScreen(
          details: await reports.details(),
          service: PassWeather(reports),
        ),
      );
    case 'replay':
      push(
        UserJourneyMapScreen(
          fileUrl: reports.journey.file,
          title: title,
          eventId: 1,
          journeyId: 31,
        ),
      );
    case 'live':
      tick = 0;
      positionMetres = Crew.starts.first.toDouble();
      final stage = RideStage.current(await reports.details())!;
      crew.publish(0);
      push(
        Scaffold(
          body: SafeArea(
            child: RideMap(
              key: liveKey,
              fileUrl: stage.file,
              title: title,
              live: stage,
              positions: crew,
              event: true,
              onReady: () {
                liveReady = true;
                fix(parked: true);
              },
              onFallback: () {
                liveReady = false;
              },
            ),
          ),
        ),
      );
    case 'guide':
    case 'bends':
      tick = 0;
      bends = name == 'bends';
      if (bends) positionMetres = 48292;
      push(
        GuidancePage(
          title: title,
          route: reports.route,
          onlineMap: true,
          conditions: () => GuideConditionsService(
            LocalBulletin(reports, now),
            client: forecastClient(),
          ),
          positions: gps.stream,
          clock: () => now,
          options: const GuideOptions(background: false),
        ),
      );
    case 'park':
      fix(parked: true);
    case 'fix':
      tick++;
      fix();
    case 'convoy':
      driving?.cancel();
      fix(parked: true);
      driving = Timer.periodic(const Duration(milliseconds: 200), (timer) {
        crew.publish(timer.tick * .4);
        if (timer.tick >= 45) timer.cancel();
      });
    case 'drive':
      driving?.cancel();
      // Half-second GPS samples on a compressed simulation clock. Distances
      // integrate the recording's speed curve, including braking at each apex.
      driving = Timer.periodic(const Duration(milliseconds: 180), (timer) {
        final m = positionMetres!;
        positionMetres =
            m + .5 * reports.speed[reports.index(m)].clamp(6.1, 14.0);
        tick++;
        fix();
        if (tick >= 152) timer.cancel();
      });
    case 'report':
      unawaited(
        UserJourneyModal(
          journey: reports.journey,
          isCurrentEvent: false,
        ).show(nav.overlay!.context),
      );
    case 'scroll':
      final scrolls = elements(WidgetsBinding.instance.rootElement!)
          .whereType<StatefulElement>()
          .map((e) => e.state)
          .whereType<ScrollableState>()
          .where(
            (s) =>
                s.position.hasContentDimensions &&
                s.position.axis == Axis.vertical &&
                s.position.maxScrollExtent > 50,
          );
      final profiles = elements(WidgetsBinding.instance.rootElement!)
          .where((e) => e.widget.runtimeType.toString() == 'TurnProfile');
      final pos = profiles.isEmpty
          ? scrolls.last.position
          : Scrollable.of(profiles.first).position;
      await pos.animateTo(
        (pos.pixels + 270).clamp(0, pos.maxScrollExtent),
        duration: const Duration(milliseconds: 1420),
        curve: Curves.easeInOutCubic,
      );
    default:
      if (!name.startsWith('tap-')) throw ArgumentError(name);
      tap(name.substring(4));
  }
}

Future<void> main() async {
  if (!kDebugMode) throw UnsupportedError('Debug only');
  WidgetsFlutterBinding.ensureInitialized();
  await InAppWebViewController.setWebContentsDebuggingEnabled(true);
  final files = '${(await getApplicationSupportDirectory()).path}/studio';
  reports = Pass(await File('$files/galibier.json').readAsString());
  crew = Crew(reports, [
    for (int i = 0; i < riders.length; i++)
      await File('$files/rider$i.jpg').readAsBytes(),
  ]);
  await initializeDateFormatting('fr_FR');
  Intl.defaultLocale = 'fr_FR';
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  PreviewTiles.shared = PreviewTiles(
    fetch: (_, _) => throw const SocketException('offline'),
  );
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8431);
  final errors = <String>[];
  FlutterError.onError = (error) {
    errors.add(error.exceptionAsString().split('\n').first);
    FlutterError.presentError(error);
  };
  server.listen((request) async {
    final path = request.uri.pathSegments;
    final response = request.response;
    try {
      if (path.first == 'cover') {
        response.headers.contentType = ContentType('image', 'jpeg');
        response.add(
          await File('$files/${covers[int.parse(path.last)]}.jpg')
              .readAsBytes(),
        );
      } else if (path.first == 'avatar') {
        response.headers.contentType = ContentType('image', 'jpeg');
        response.add(crew.portraits[int.parse(path.last)]);
      } else if (path.first == 'trace') {
        response.headers.contentType = ContentType.json;
        response.write(reports.recording(int.parse(path.last)));
      } else if (path.first == 'state') {
        await WidgetsBinding.instance.endOfFrame;
        final all = elements(WidgetsBinding.instance.rootElement!).toList();
        response.write(
          jsonEncode({
            'labels': all.map(label).nonNulls.toList(),
            'types': all
                .map((e) => e.widget.runtimeType.toString())
                .toSet()
                .toList(),
            'errors': errors,
            'web': liveReady,
            'distance': reports.route.length,
            'turn': reports.turnAt,
            'images': PaintingBinding.instance.imageCache.pendingImageCount,
          }),
        );
      } else if (request.method == 'POST') {
        await action(path.single);
      } else {
        response.statusCode = 404;
      }
    } catch (e) {
      response.statusCode = 400;
      response.write(e.toString());
    }
    await response.close();
  });
  runApp(
    MultiProvider(
      providers: [
        RepositoryProvider(
          create: (_) => DioClient(host: 'http://127.0.0.1:8431'),
        ),
        RepositoryProvider(
          create: (_) => EventRepository(eventApi: Club(DateTime.now())),
        ),
        RepositoryProvider<EventParticipationRepository>.value(
          value: EventParticipationRepository(eventParticipationsApi: reports),
        ),
        RepositoryProvider<ImageRepository>.value(
          value: ImageRepository(imageApi: reports),
        ),
        RepositoryProvider<UserJourneyRepository>.value(value: reports),
        ListenableProvider<OfflineLibrary?>.value(value: library),
        BlocProvider<AuthBloc>.value(value: _Auth()),
        BlocProvider<ProfileBloc>.value(value: _Profile()),
        BlocProvider<MyPositionBloc>.value(value: _Position()),
        BlocProvider<NotificationBloc>.value(value: _Inbox()),
      ],
      child: ValueListenableBuilder(
        valueListenable: theme,
        builder: (_, mode, _) => MaterialApp.router(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('fr', 'FR')],
          locale: const Locale('fr', 'FR'),
          theme: HollyTheme.light,
          darkTheme: HollyTheme.dark,
          themeMode: mode,
          themeAnimationDuration: const Duration(milliseconds: 220),
          routerConfig: router.config(),
        ),
      ),
    ),
  );
}
