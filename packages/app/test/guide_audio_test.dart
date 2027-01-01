import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_details.dart';
import 'package:hollybike/journey/navigation/guide_fuel.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'crew_watch_test.dart' as club;
import 'event/visual_helpers.dart';
import 'guide_conditions_test.dart' as feed;
import 'navigation_test.dart' show fix, journey;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  test(
    'voice and display options round-trip without enabling any data source',
    () {
      const defaults = GuideOptions();
      final chosen = defaults
          .withSound(GuideSound.weather, false)
          .withSound(GuideSound.group, false)
          .copyWith(alertsOnly: true, keepAwake: false, background: false);
      final restored = GuideOptions.read(jsonDecode(jsonEncode(chosen)));
      expect(restored.toJson(), chosen.toJson());
      expect(restored.alertsOnly, isTrue);
      expect(restored.background || restored.keepAwake, isFalse);
      expect(restored.allows(GuideSound.weather), isFalse);
      expect(
        restored.withSound(GuideSound.group, true).allows(GuideSound.group),
        isTrue,
      );
      expect(restored.allows(GuideSound.group), isFalse);
      expect(GuideSound.values.every(defaults.allows), isTrue);
      expect(
        GuideOptions.read({
          'discreet': 'invalid',
          'muted': ['unknown', 9],
        }).toJson(),
        defaults.toJson(),
      );
      expect(restored.toJson().containsKey('weatherEnabled'), isFalse);
    },
  );

  test(
    'repeating reads the current turn, not a passed junction or a stale fix',
    () {
      final session = journey();
      final voice = GuideAnnouncements();
      expect(voice.repeat(session, 0), isNull);
      session.accept(fix(0, 60, 0), 0);
      expect(voice.repeat(session, 0), contains('D 912'));
      session.accept(fix(0, 150, 5000), 5000);
      expect(
        voice.next(session, const GuideScene(), 5000),
        contains('150 mètres'),
      );
      session.accept(fix(30, 300, 16000, heading: 90), 16000);
      expect(voice.repeat(session, 16000), contains('Au giratoire'));
      expect(voice.repeat(session, 27000), isNull);
      session.suspend();
      expect(voice.repeat(session, 16000), isNull);
    },
  );

  test('a distant reading uses spoken kilometres without consuming the approach cue', () {
    final session = GuideSession(feed.route());
    final voice = GuideAnnouncements();
    session.accept(GuideFix(feed.point(48800), 0, 3, 10, 0), 0);
    expect(voice.repeat(session, 0), 'Dans 1 kilomètre et 200 mètres, Arrivée');
    session.accept(GuideFix(feed.point(49900), 100000, 3, 10, 0), 100000);
    expect(
      voice.next(session, const GuideScene(), 100000),
      contains('100 mètres'),
    );
  });

  test(
    'enabling voice keeps an imminent hazard ahead of a distant maneuver',
    () {
      final session = journey()..accept(fix(0, 60, 0), 0);
      final voice = GuideAnnouncements();
      const scene = GuideScene(
        alerts: [
          GuideAlert(
            '1',
            'Gravillons',
            '',
            Icons.warning_rounded,
            speech: 'Gravillons',
            urgent: true,
            distance: 40,
          ),
        ],
      );
      expect(voice.next(session, scene, 0, repeatTurn: true), 'Gravillons');
      expect(voice.repeat(session, 1000), contains('D 912'));
    },
  );

  test('alerts-only mode leaves turns on the screen and routes warnings around muted categories', () {
    final session = journey()..accept(fix(0, 275, 0), 0);
    final voice = GuideAnnouncements();
    const scene = GuideScene(
      alerts: [
        GuideAlert(
          '1',
          'Bouchon',
          '',
          Icons.traffic_rounded,
          speech: 'Bouchon',
          sound: GuideSound.traffic,
        ),
        GuideAlert(
          '2',
          'Gravillons',
          '',
          Icons.warning_rounded,
          speech: 'Gravillons',
        ),
      ],
    );
    final options = const GuideOptions(alertsOnly: true)
        .withSound(GuideSound.traffic, false);
    expect(voice.next(session, scene, 0, options: options), 'Gravillons');
    expect(voice.next(session, scene, 500, options: options), isNull);
    expect(scene.alerts, hasLength(2));
    expect(session.next.road, 'D 912');
    expect(voice.next(session, scene, 1000), contains('D 912'));
    expect(voice.next(session, scene, 2000), isNull);
  });

  test('an unconfirmed heading stays silent, a confirmed wrong way and arrival are still spoken', () {
    const options = GuideOptions(alertsOnly: true);
    final voice = GuideAnnouncements();
    final session = journey()..accept(fix(0, 160, 0), 0);
    for (final t in [1000, 2000, 3000]) {
      session.accept(fix(0, 160 - t / 100, t, heading: 180), t);
      if (t < 3000) expect(voice.repeat(session, t), isNull);
    }
    expect(
      voice.next(session, const GuideScene(), 3000, options: options),
      contains('opposé'),
    );
    expect(voice.repeat(session, 3000), contains('opposé'));
    session.accept(fix(898, 700, 78000, heading: 90), 78000);
    expect(
      voice.next(session, const GuideScene(), 78000, options: options),
      'Vous êtes arrivé',
    );
    expect(
      voice.next(session, const GuideScene(), 78010, options: options),
      isNull,
    );
  });

  test('the navigation scene classifies route, crew, reserve and stop alerts for speech', () async {
    final now = feed.now;
    final session = GuideSession(
      feed.route(
        stops: [
          {'meters': 350, 'kind': 'food', 'name': 'Auberge'},
        ],
      ),
    )..accept(GuideFix(feed.point(0), now, 3, 12, 0), now);
    final crew = club.watch()
      ..connection(true)
      ..update(club.group(10, signals: const {3: ('mechanical', 9)}));
    final source = GuideConditionsService(
      feed.TestBulletin([feed.notice('gravel', 150), feed.notice('slow', 750)]),
      client: MockClient((r) async => feed.weatherResponse(r)),
    );
    addTearDown(source.close);
    final data = await source.load(session, now, weather: true);
    final frame = GuideScene.read(
      session,
      now,
      crew: crew,
      conditions: data,
      weatherEnabled: true,
      fuel: GuideFuel.read(
        {
          'bike': {'tank': 18, 'reserve': 20},
          'reading': {'key': 'step:5', 'time': now, 'limit': 26000},
          'consumption': 5,
        },
        'step:5',
        now,
      ),
    );
    expect(frame.alerts.map((a) => a.sound), containsAll(GuideSound.values));
    expect(frame.alerts.first.title, 'Gravillons');
    final onlyTraffic = GuideSound.values
        .where((sound) => sound != GuideSound.traffic)
        .fold(
          const GuideOptions(),
          (options, sound) => options.withSound(sound, false),
        );
    expect(
      GuideAnnouncements().next(session, frame, now, options: onlyTraffic),
      contains('Trafic ralenti'),
    );
  });

  testWidgets(
    'large-text controls separate speech, weather consent, privacy and display power',
    (t) async {
      const size = Size(320, 590);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final now = DateTime.now().millisecondsSinceEpoch;
      final session = journey()..accept(fix(0, 50, now, speed: 0), now);
      var options = const GuideOptions();
      var repeats = 0;
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(1.4),
            ),
            child: StatefulBuilder(
              builder: (_, update) => GuideDetails(
                scene: const GuideScene(),
                session: session,
                theme: HollyTheme.light,
                online: false,
                onlineMap: false,
                backgroundSupported: true,
                backgroundIssue: options.background
                    ? 'Autorisez les notifications'
                    : null,
                onRepeat: () => repeats++,
                onClose: () {},
                onRefresh: () {},
                onMap: (_) {},
                onWeather: (_) =>
                    fail('Speech settings cannot enable weather data'),
                options: options,
                onOptions: (value) => update(() => options = value),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String text) async {
        final label = find.text(text);
        await t.ensureVisible(label);
        await t.pumpAndSettle();
        await t.tap(label);
        await t.pumpAndSettle();
      }

      expect(
        find.text('Autorisez les notifications').hitTestable(),
        findsOneWidget,
      );
      await tap('Voix et intercom');
      await tap('Répéter la consigne');
      expect(repeats, 1);
      await tap('Alertes uniquement');
      await tap('Météo');
      expect(options.alertsOnly, isTrue);
      expect(options.allows(GuideSound.weather), isFalse);
      await tap('Écran et notification');
      await tap('Notification discrète');
      await tap('Garder l’écran allumé');
      await tap('Guidage écran éteint');
      expect(
        options.keepAwake || options.discreet || options.background,
        isFalse,
      );
      expect(find.text('Autorisez les notifications'), findsNothing);
      expect(find.text('Guidage au premier plan'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
