import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/home/departure.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_card.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/event/home/home_plan.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/weather/services/weather_forecast_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'poll_fixture.dart';
import 'visual_helpers.dart';

class _Account extends Fake implements AuthBloc {
  _Account(PollAccount account)
    : state = AuthConnected(authSession: account.user!);
  @override
  AuthState state;
  final updates = StreamController<AuthState>.broadcast();
  @override
  Stream<AuthState> get stream => updates.stream;

  void disconnect() {
    state = const AuthDisconnected();
    updates.add(state);
  }
}

MinimalEvent _trip(
  DateTime date, {
  int id = 1,
  EventStatusState status = EventStatusState.scheduled,
}) => MinimalEvent.empty().copyWith(
  id: id,
  name: 'Les balcons du lac du Bourget',
  startDate: date,
  updatedAt: date.subtract(const Duration(days: 3)),
  distance: 86400,
  participantsCount: 12,
  status: status,
);

EventDetails _details(MinimalEvent trip) {
  final base = EventDetails.empty();
  return base.copyWith(
    event: base.event.copyWith(
      id: trip.id,
      name: trip.name,
      status: trip.status,
      startDate: trip.startDate,
    ),
    callerParticipation: EventCallerParticipation(
      userId: 7,
      isImagesPublic: false,
      role: EventRole.member,
      joinedDateTime: trip.updatedAt,
      journey: null,
      hasRecordedPositions: false,
    ),
    currentJourney: MinimalJourney.fromJson({
      'id': 42,
      'file': 'https://test.invalid/tour.gpx',
      'start': {
        'latitude': 45.57529,
        'longitude': 5.91666,
        'city_name': 'Chambéry',
        'place_type': 'city',
      },
    }),
  );
}

void main() {
  final start = DateTime(2026, 6, 14, 9);
  final event = _trip(start);
  testWidgets('Un changement de club recolore tout le paysage à l’arrêt', (
    tester,
  ) async {
    final key = GlobalKey();
    final landscape = HomeLandscape(
      now: DateTime(2026, 4, 17, 22),
      sky: Sky.clear,
    );
    // Two single-hue palettes make even small leftover details detectable.
    for (final (seed, channel) in [('#ff9090', 0), ('#90ff90', 1)]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.club(Brightness.dark, {'accent': seed}),
          themeAnimationDuration: Duration.zero,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(width: 360, child: landscape),
              ),
            ),
          ),
        ),
      );
      final layer =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final valid = await tester.runAsync(() async {
        final image = await layer.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        final pixels = data!.buffer.asUint8List();
        for (var i = 0; i < pixels.length; i += 4) {
          if (pixels[i + channel] < pixels[i + 2] ||
              pixels[i + 1 - channel] != pixels[i + 2]) {
            return false;
          }
        }
        return true;
      });
      expect(valid, isTrue, reason: seed);
    }
  });
  test('Un démarrage et une fin sans heure explicite suivent les bornes du serveur', () {
    HomePlan at(DateTime now) => HomePlan.personal([event], now);
    expect(at(DateTime(2026, 6, 13, 23, 59)).phase, HomePhase.prepare);
    expect(at(DateTime(2026, 6, 14)).phase, HomePhase.today);
    expect(at(start).phase, HomePhase.ride);
    expect(at(start.add(const Duration(hours: 4))).phase, HomePhase.memories);
    expect(at(DateTime(2026, 6, 21, 13)).phase, HomePhase.explore);
    expect(
      at(start).countdown(start.subtract(const Duration(seconds: 45))),
      'Départ imminent',
    );
    expect(
      at(start).countdown(start.subtract(const Duration(minutes: 63))),
      'Dans 1 h 03',
    );
  });
  test('Le suivi actif prime sur les autres sorties, même avec des dates désordonnées', () {
    final second = _trip(start.add(const Duration(minutes: 10)), id: 2);
    final later = _trip(start.add(const Duration(hours: 2)), id: 3);
    final now = start.add(const Duration(hours: 1));
    expect(HomePlan.personal([second, later, event], now).event, second);
    expect(
      HomePlan.personal([event, later, second], now, tracking: 1).event,
      event,
    );
    expect(
      HomePlan.personal([second, later, event], now, tracking: 3).event,
      second,
    );
  });
  test(
    'Retour de balade pendant un jour sauf si le prochain départ est proche',
    () {
      final finished = event.copyWith(
        status: EventStatusState.finished,
        updatedAt: start.add(const Duration(hours: 1)),
      );
      final next = _trip(DateTime(2026, 6, 18), id: 2);
      final tomorrow = _trip(DateTime(2026, 6, 15, 8), id: 3);
      final now = DateTime(2026, 6, 14, 11);
      expect(
        HomePlan.personal([finished, next], now).phase,
        HomePhase.memories,
      );
      expect(
        HomePlan.personal([finished, next, tomorrow], now).event,
        tomorrow,
      );
      expect(
        HomePlan.personal([
          next,
          finished,
        ], now.add(const Duration(days: 1))).event,
        next,
      );
      expect(
        HomePlan.personal([finished], now.add(const Duration(days: 2))).event,
        finished,
      );
    },
  );
  test(
    'Découverte exclut les brouillons, les annulations et les départs passés',
    () {
      final next = _trip(start.add(const Duration(days: 1)), id: 2);
      final ignored = [
        event.copyWith(status: EventStatusState.pending),
        event.copyWith(status: EventStatusState.canceled),
      ];
      expect(HomePlan.personal(ignored, start).phase, HomePhase.explore);
      expect(HomePlan.discover([event, ...ignored], start), isNull);
      expect(
        HomePlan.discover([
          next,
          ...ignored,
          event,
        ], start.subtract(const Duration(minutes: 1)))?.event,
        event,
      );
    },
  );
  test('Une demande n’est jamais une participation, même après le départ', () {
    final now = start.subtract(const Duration(hours: 1));
    final waiting = event.copyWith(
      id: 2,
      registration: EventRegistration.waiting,
    );
    final offer = event.copyWith(
      id: 3,
      registration: EventRegistration.offered,
      offerDeadline: now.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
    );
    final other = offer.copyWith(
      id: 4,
      offerDeadline: start.millisecondsSinceEpoch,
    );
    expect(HomePlan.personal([waiting], now).phase, HomePhase.waiting);
    expect(HomePlan.personal([waiting, event], now).phase, HomePhase.today);
    final urgent = HomePlan.personal([event, other, offer], now);
    expect(urgent.event, offer);
    expect(urgent.countdown(now), 'Encore 5 min');
    expect(
      urgent.countdown(now.add(const Duration(minutes: 5))),
      'Offre expirée',
    );
    expect(HomePlan.discover([waiting, offer], now)?.phase, HomePhase.offered);
    expect(
      HomePlan.personal([
        waiting,
        offer,
      ], now.add(const Duration(minutes: 5))).event,
      waiting,
    );
    expect(
      HomePlan.personal([waiting, other, offer], start).phase,
      HomePhase.explore,
    );
    expect(
      HomePlan.personal([
        waiting,
        offer,
      ], start.add(const Duration(days: 1))).event,
      isNull,
    );
    expect(
      HomePlan.personal([offer.copyWith(offerDeadline: null)], now).event,
      isNull,
    );
  });
  test(
    'Météo du créneau de départ près de minuit UTC, sans compte ni GPS',
    () async {
      final when = DateTime.utc(2026, 12, 31, 23, 45);
      final times = [
        DateTime.utc(2026, 12, 31, 23).millisecondsSinceEpoch ~/ 1000,
      ];
      final client = MockClient((req) async {
        final query = req.url.queryParameters;
        expect(req.url.host, 'api.open-meteo.com');
        final day = when.toLocal();
        expect(
          query['start_date'],
          DateTime(
            day.year,
            day.month,
            day.day,
          ).toUtc().toIso8601String().substring(0, 10),
        );
        expect(query['timeformat'], 'unixtime');
        expect(query['latitude'], '45.575');
        expect(query['longitude'], '5.917');
        expect(req.headers.containsKey('authorization'), isFalse);
        return http.Response(
          jsonEncode({
            'hourly': {
              'time': times,
              'weather_code': [71],
              'temperature_2m': [-1.6],
            },
          }),
          200,
        );
      });
      final result = await DepartureWeather.fetch(
        WeatherForecastApi(
          client: client,
          now: () => when.subtract(const Duration(hours: 2)),
        ),
        _details(event).journey!.start!,
        when,
      );
      expect(result?.degrees, -2);
      expect(result?.sky, Sky.snow);
      for (final codes in [
        [],
        [null],
        [999],
      ]) {
        final missing = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'hourly': {
                'time': times,
                'weather_code': codes,
                'temperature_2m': [2],
              },
            }),
            200,
          ),
        );
        await expectLater(
          DepartureWeather.fetch(
            WeatherForecastApi(
              client: missing,
              now: () => when.subtract(const Duration(hours: 2)),
            ),
            _details(event).journey!.start!,
            when,
          ),
          throwsFormatException,
        );
      }
    },
  );

  group('Accueil de la sortie', () {
    loadVisualFonts();
    testWidgets(
      'Préparatifs · la demande en cours fournit le rendez-vous et les options de guidage',
      (t) async {
        final trip = _trip(
          DateTime.now()
              .add(const Duration(days: 1))
              .copyWith(hour: 14, minute: 5),
        );
        final account = PollAccount();
        final auth = _Account(account);
        addTearDown(auth.updates.close);
        final client = DioClient(authPersistence: account);
        addTearDown(client.dio.close);
        final key = GlobalKey();
        final pending = Completer<EventDetails>();
        DepartureTarget? target;
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(360, 800);
        addTearDown(t.view.reset);
        await t.pumpWidget(
          RepositoryProvider.value(
            value: client,
            child: BlocProvider<AuthBloc>.value(
              value: auth,
              child: RepaintBoundary(
                key: key,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: HollyTheme.dark,
                  home: Scaffold(
                    body: Builder(
                      builder: (context) => TextButton(
                        onPressed: () async {
                          target = await showDeparture(
                            context,
                            trip,
                            pending.future,
                            forecast: const DepartureWeather(9, 3),
                          );
                        },
                        child: const Text('Préparer mon départ'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Préparer mon départ'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        final details = _details(trip);
        pending.complete(
          details.copyWith(
            journeySteps: [
              EventJourneyStep(
                id: 12,
                journeyId: 42,
                name: 'Lac',
                position: 1,
                isCurrent: true,
                journey: details.currentJourney!,
              ),
            ],
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Chambéry'), findsOneWidget);
        expect(find.textContaining('14:05'), findsOneWidget);
        expect(find.text('Points à vérifier'), findsOneWidget);
        expect(find.text('Tester l’intercom'), findsNothing);
        await capture(t, key, 'home-departure');
        await t.tap(find.text('Rejoindre le départ'));
        await t.pumpAndSettle();
        for (final label in [
          'Guidage HollyBike',
          'Google Maps',
          'Waze',
          'Copier les coordonnées',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        await capture(t, key, 'home-directions');
        await t.tap(find.byTooltip('Fermer').last);
        await t.pumpAndSettle();
        expect(target, isNull);
        await t.tap(find.text('Voir l’itinéraire'));
        await t.pumpAndSettle();
        expect(target, (map: true, step: 12));

        // Switching accounts also closes any nested direction picker.
        await t.tap(find.text('Préparer mon départ'));
        await t.pumpAndSettle();
        await t.tap(find.text('Rejoindre le départ'));
        await t.pumpAndSettle();
        auth.disconnect();
        await t.pumpAndSettle();
        expect(find.text('Guidage HollyBike'), findsNothing);
        expect(find.text('Avant le départ'), findsNothing);
        expect(target, isNull);
      },
    );
    for (final reduced in [false, true]) {
      testWidgets(
        'Chargement du départ en deux temps · animations réduites $reduced',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 384);
          addTearDown(tester.view.reset);
          final now = DateTime(2026, 12, 26, 3);
          final trip = _trip(DateTime(2026, 12, 27, 14))
              .copyWith(name: 'La dernière balade de l’année', distance: 28000);
          final plan = HomePlan.personal([trip], now);
          final key = GlobalKey();
          final calls = <HomeAction>[];
          Future<void> render(int step) => tester.pumpWidget(
            MaterialApp(
              theme: HollyTheme.dark,
              home: RepaintBoundary(
                key: key,
                child: MediaQuery(
                  data: MediaQueryData(disableAnimations: reduced),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: HomeCard(
                        plan: plan,
                        now: now,
                        details: step >= 1 ? _details(trip) : null,
                        forecast: step >= 2
                            ? const DepartureWeather(8, 3)
                            : null,
                        onAction: calls.add,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await render(0);
          final title = tester.getTopLeft(find.text(trip.name));
          // The same preparation target is available during the first load.
          expect(
            find.text('Préparer mon départ').hitTestable(),
            findsOneWidget,
          );
          double weatherOpacity() => tester
              .widget<FadeTransition>(
                find.descendant(
                  of: find.byType(ContentReveal),
                  matching: find.byType(FadeTransition),
                ),
              )
              .opacity
              .value;
          for (var frame = 0; frame <= 45; frame++) {
            if (frame == 9) await render(1);
            if (frame == 21) await render(2);
            if (frame == 10) {
              // The old full-width control and the newly split row must
              // never receive a tap while they overlap in the crossfade.
              expect(
                find.text('Préparer mon départ').hitTestable(),
                reduced ? findsOneWidget : findsNothing,
              );
              expect(find.text('Voir la sortie'), findsNothing);
            }
            if (frame == 18) {
              expect(find.text('Voir la sortie'), findsNothing);
              expect(find.textContaining('Départ à Chambéry'), findsOneWidget);
              expect(
                find.text('Préparer mon départ').hitTestable(),
                findsOneWidget,
              );
            }
            if (frame == 23) {
              expect(weatherOpacity(), reduced ? 1 : inExclusiveRange(0, 1));
            }
            expect(tester.getTopLeft(find.text(trip.name)), title);
            if (!reduced) await capture(tester, key, 'depart-$frame');
            await tester.pump(const Duration(milliseconds: 40));
          }
          await render(2);
          expect(weatherOpacity(), 1);
          expect(find.text('8 °C'), findsOneWidget);
          await tester.tap(find.text('Météo'));
          await tester.tap(find.text('8 °C'));
          expect(calls, [HomeAction.weather, HomeAction.weather]);
          await tester.pump(const Duration(seconds: 10));
          await tester.pumpAndSettle();
          expect(tester.binding.transientCallbackCount, 0);
        },
      );
    }
    for (final (phase, now, date, forecast, actions) in [
      (
        HomePhase.discover,
        DateTime(2026, 3, 26, 11),
        DateTime(2026, 3, 28, 10),
        null,
        [HomeAction.details],
      ),
      (
        HomePhase.prepare,
        DateTime(2026, 10, 7, 17, 30),
        DateTime(2026, 10, 10, 9),
        const DepartureWeather(13, 61),
        [HomeAction.prepare, HomeAction.weather],
      ),
      (
        HomePhase.today,
        DateTime(2026, 5, 2, 7, 45),
        DateTime(2026, 5, 2, 9),
        const DepartureWeather(18, 1),
        [HomeAction.directions, HomeAction.prepare],
      ),
      (
        HomePhase.ride,
        DateTime(2026, 7, 5, 13),
        DateTime(2026, 7, 5, 11),
        null,
        [HomeAction.ride, HomeAction.map],
      ),
      (
        HomePhase.memories,
        DateTime(2026, 12, 12, 21),
        DateTime(2026, 12, 12, 10),
        null,
        [HomeAction.details, HomeAction.film],
      ),
    ]) {
      testWidgets('Raccourcis, thème et accessibilité · ${phase.name}', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        final status = switch (phase) {
          HomePhase.ride => EventStatusState.now,
          HomePhase.memories => EventStatusState.finished,
          _ => EventStatusState.scheduled,
        };
        final trip = _trip(date, status: status);
        final plan = phase == HomePhase.discover
            ? HomePlan.discover([trip], now)!
            : HomePlan.personal([trip], now);
        expect(plan.phase, phase);
        final key = GlobalKey();
        final calls = <HomeAction>[];
        Future<void> render({bool large = false}) => tester.pumpWidget(
          MaterialApp(
            theme: phase == HomePhase.discover || phase == HomePhase.today
                ? HollyTheme.light
                : HollyTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(
                disableAnimations: large,
                textScaler: TextScaler.linear(large ? 2 : 1),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: RepaintBoundary(
                    key: key,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: HomeCard(
                        plan: plan,
                        now: now,
                        forecast: forecast,
                        details: phase == HomePhase.discover
                            ? null
                            : _details(trip),
                        summary: phase == HomePhase.memories
                            ? EventSummary.fromJson({
                                'participants': 12,
                                'completedRiders': 10,
                                'openRecordings': 0,
                                'steps': 2,
                                'photos': 18,
                                'plannedMeters': 86400,
                              })
                            : null,
                        onAction: calls.add,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await render();
        await tester.pump(const Duration(seconds: 4));
        expect(tester.takeException(), isNull);
        if (phase == HomePhase.memories) {
          expect(find.textContaining('18 photos'), findsOneWidget);
          expect(find.text('Voir mon bilan').hitTestable(), findsOneWidget);
        }
        if (forecast != null) {
          expect(find.text('${forecast.degrees} °C'), findsOneWidget);
        }
        await capture(tester, key, 'home-${phase.name}');
        await tester.tap(find.text(trip.name));
        for (final action in actions) {
          await tester.tap(find.byKey(ValueKey(action)));
        }
        expect(calls, [HomeAction.details, ...actions]);
        tester.view.physicalSize = const Size(320, 800);
        await render(large: true);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.binding.hasScheduledFrame, isFalse);
      });
    }
  });
}
