// Dedicated debug entry point, never imported from lib/.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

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
import 'package:hollybike/profile/rider/rider_screen.dart';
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
final reports = Reports();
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
final route = guideRoute();
final clock = DateTime(2026, 9, 20, 9, 30);
int tick = 0;
Timer? driving;
DateTime get now => clock.add(Duration(milliseconds: tick * 500));
void fix() {
  final point = route.point(76 + tick * 5.0);
  gps.add(
    Position(
      longitude: point.x,
      latitude: point.y,
      timestamp: now,
      accuracy: 3,
      altitude: 485,
      altitudeAccuracy: 3,
      heading: 0,
      headingAccuracy: 1,
      speed: 10,
      speedAccuracy: 1,
    ),
  );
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
      nav.popUntil((r) => r.isFirst);
    case 'ride':
      push(SoloPage(library: library, owner: 1));
    case 'guide':
      tick = 0;
      push(
        GuidancePage(
          title: 'Le tour du lac',
          route: route,
          positions: gps.stream,
          clock: () => now,
          options: const GuideOptions(background: false),
        ),
      );
    case 'fix':
      fix();
    case 'drive':
      driving?.cancel();
      driving = Timer.periodic(const Duration(milliseconds: 500), (timer) {
        tick++;
        fix();
        if (tick >= 24) timer.cancel();
      });
    case 'journal':
      push(RiderScreen(source: GarageData()));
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
      final pos = scrolls.last.position;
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

// Original geometric club covers, delivered like event uploads on loopback.
Future<Uint8List> cover(int index) async {
  final r = ui.PictureRecorder(), canvas = Canvas(r);
  const bounds = Rect.fromLTWH(0, 0, 640, 640);
  final c = HollyTheme.dark.colorScheme;
  canvas.drawRect(
    bounds,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c.primaryContainer, c.secondary],
      ).createShader(bounds),
  );
  canvas.drawCircle(
    Offset(420 - index % 3 * 80, 218),
    115,
    Paint()..color = c.secondaryFixed,
  );
  for (var i = 0; i < 4; i++) {
    final h = 210.0 + i * 83;
    canvas.drawPath(
      Path()
        ..moveTo(0, h + 116)
        ..lineTo(126, h)
        ..lineTo(390, h + 93)
        ..lineTo(540, h - 42)
        ..lineTo(640, h + 34)
        ..lineTo(640, 640)
        ..lineTo(0, 640)
        ..close(),
      Paint()..color = Color.lerp(c.secondary, c.primary, .24 + i * .23)!,
    );
  }
  final picture = r.endRecording();
  final frame = await picture.toImage(640, 640);
  final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
  frame.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

Future<void> main() async {
  if (!kDebugMode) throw UnsupportedError('Debug only');
  WidgetsFlutterBinding.ensureInitialized();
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
        response.headers.contentType = ContentType('image', 'png');
        response.add(await cover(int.parse(path.last)));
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
          value: Members(),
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
