import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_notification.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'crew_watch_test.dart' as club;
import 'guide_conditions_test.dart' as feed;
import 'navigation_test.dart' show fix, journey, leave, link, track;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GuideNotificationFrames frames;
  setUp(() => frames = GuideNotificationFrames());

  Map<String, Object?>? update(
    GuideSession session,
    int now, {
    GuideScene? scene,
    bool voice = true,
    bool discreet = false,
    String? issue,
    bool force = false,
  }) => frames.next(
    session,
    scene ?? GuideScene.read(session, now),
    now,
    voice: voice,
    discreet: discreet,
    issue: issue,
    force: force,
  );

  test('GPS states immediately replace stale turns and ETA until recovery', () {
    final session = journey();
    expect(update(session, 0)!['title'], 'Recherche du GPS');
    session.accept(fix(0, 60, 100), 100);
    final turn = update(session, 100)!;
    expect(turn['title'], '240 m · Tournez à droite');
    expect(turn['chip'], '240 m');
    expect(turn['direction'], 'right');
    expect(turn['detail'], 'D 912');
    expect(turn['summary'], contains('Arrivée'));
    expect(turn['progress'], inInclusiveRange(1, 999));
    final stale = update(session, 10200)!;
    expect(stale['title'], 'Signal GPS perdu');
    expect(stale['direction'], 'gps');
    expect(stale['summary'], isEmpty);
    expect(stale.containsKey('progress'), isFalse);
    expect(stale['urgent'], isTrue);
    expect(stale.toString(), isNot(contains('D 912')));
    session.suspend();
    expect(
      update(session, 10300, issue: 'GPS désactivé')!['title'],
      'GPS désactivé',
    );
    session.accept(fix(0, 90, 10400), 10400);
    expect(update(session, 10400)!['chip'], '210 m');
  });

  test(
    'GPS accuracy changes publish even with the same maneuver and distance',
    () {
      final session = journey()..accept(fix(0, 60, 100), 100);
      final first = update(session, 100)!;
      expect(first['gps'], 'ok');
      expect(session.accept(fix(0, 60, 200, accuracy: 34), 200), isTrue);
      final weak = update(session, 200)!;
      expect(weak['title'], first['title']);
      expect(weak['gps'], 'weak');
      expect(update(session, 250), isNull);
      expect(session.accept(fix(0, 60, 300), 300), isTrue);
      expect(update(session, 300)!['gps'], 'ok');
    },
  );

  test(
    'roadbook milestones are spaced, bounded and removed in discreet mode',
    () {
      final route = GuideRoute.read({
        ...track(),
        'schedule': [
          for (final m in [120, 121, 260, 440, 640, 800, 900])
            {'meters': m, 'kind': 'fuel', 'name': 'Station privée'},
        ],
      });
      final session = GuideSession(route)..accept(fix(0, 60, 100), 100);
      final frame = update(session, 100)!;
      final marks = frame['stops'] as List<int>;
      expect(marks, hasLength(5));
      for (var i = 1; i < marks.length; ++i) {
        expect(marks[i] - marks[i - 1], greaterThanOrEqualTo(36));
      }
      expect(frame.toString(), isNot(contains('Station privée')));
      expect(
        update(session, 101, discreet: true)!.containsKey('stops'),
        isFalse,
      );
    },
  );

  test(
    'fresh group distress survives loss of our fix without stale directions',
    () {
      final session = journey()..accept(fix(0, 60, 100), 100);
      final frame = update(
        session,
        15000,
        scene: const GuideScene(
          alerts: [
            GuideAlert(
              'traffic',
              'Bouchon',
              '',
              Icons.warning_rounded,
              urgent: true,
              distance: 45,
            ),
            GuideAlert(
              'member',
              'Besoin d’essence',
              'Alex',
              Icons.local_gas_station_rounded,
              urgent: true,
              sound: GuideSound.group,
            ),
          ],
        ),
      )!;
      expect(frame['direction'], 'gps');
      expect(frame['alert'], 'Besoin d’essence');
      expect(frame.toString(), isNot(contains('Alex')));
      expect(frame.toString(), isNot(contains('Bouchon')));
      expect(frame['progress'], isNull);
    },
  );

  test('voice, privacy, new alerts and maneuvers bypass the time window', () {
    final session = journey()..accept(fix(0, 294, 0), 0);
    expect(update(session, 0)!['voice'], isTrue);
    expect(update(session, 1, voice: false)!['voice'], isFalse);
    final private = update(session, 2, voice: false, discreet: true)!;
    expect(private['private'], isTrue);
    expect(private.toString(), isNot(contains('D 912')));
    expect(private['title'], contains('Tournez à droite'));
    const help = GuideScene(
      alerts: [
        GuideAlert(
          'signal-12345',
          'Problème mécanique',
          'Camille Dupont',
          Icons.build_rounded,
          urgent: true,
        ),
      ],
    );
    final warning = update(
      session,
      3,
      scene: help,
      voice: false,
      discreet: true,
    )!;
    expect(warning['alert'], 'Problème mécanique');
    expect(warning['urgent'], isTrue);
    expect(warning.toString(), isNot(contains('Camille')));
    expect(warning.toString(), isNot(contains('12345')));
    expect(warning['title'], private['title']);
    expect(update(session, 4, voice: false, discreet: true)!['alert'], isNull);
    session.accept(fix(8, 300, 450, heading: 90), 450);
    final next = update(session, 450, voice: false, discreet: true)!;
    expect(next['direction'], 'circle');
    expect(next.toString(), isNot(contains('Route des Bauges')));
  });

  test('an active hazard coexists with the turn, group, forecast and traffic count', () async {
    final now = feed.now;
    final session = GuideSession(feed.route())
      ..accept(GuideFix(feed.point(1000), now, 3, 10, 0), now);
    final service = GuideConditionsService(
      feed.TestBulletin([feed.notice('gravel', 1150)]),
      client: MockClient((r) async => feed.weatherResponse(r)),
    );
    addTearDown(service.close);
    final watch = club.watch()
      ..connection(true)
      ..update(club.group(10))
      ..receive(club.fix(3, 10));
    final scene = GuideScene.read(
      session,
      now,
      crew: watch,
      conditions: await service.load(session, now, weather: true),
      weatherEnabled: true,
    );
    final frame = update(session, now, scene: scene)!;
    expect(frame['summary'], contains('1 pilote'));
    expect(frame['summary'], contains('14 °C'));
    expect(frame['summary'], contains('Trafic · 1'));
    expect(frame['alert'], 'Gravillons · 150 m');
    expect(frame['title'], contains('49 km'));
    expect(frame['urgent'], isTrue);
    for (final sensitive in ['Camille', 'D 123', '6.123456']) {
      expect(frame.toString(), isNot(contains(sensitive)));
    }
    final private = update(session, now, scene: scene, discreet: true)!;
    expect(private['alert'], frame['alert']);
    expect(private['summary'], isNot(contains('pilote')));
  });

  test('unchanged progress text coalesces GPS ticks between heartbeats', () {
    final session = GuideSession(feed.route());
    final posts = <int>[];
    for (var i = 0; i <= 30; i++) {
      final time = i * 1000;
      session.accept(GuideFix(feed.point(i * 12), time, 3, 12, 0), time);
      if (update(session, time, scene: const GuideScene()) != null) {
        posts.add(i);
      }
    }
    expect(posts, [0, 30]);
    expect(update(session, 30100, scene: const GuideScene()), isNull);
    expect(update(session, 30100, force: true), isNotNull);
    expect(update(session, 30050), isNotNull);
  });

  test(
    'approaching a turn accelerates distance updates without GPS bursts',
    () {
      final session = journey();
      Map<String, Object?>? sample(int time, int north) {
        session.accept(fix(0, north, time), time);
        return update(session, time);
      }

      expect(sample(0, 60)!['chip'], '240 m');
      expect(sample(1000, 70), isNull);
      expect(sample(2000, 80)!['chip'], '220 m');
      expect(sample(4000, 130)!['chip'], '170 m');
      expect(sample(5000, 140)!['chip'], '160 m');
      expect(sample(5200, 150), isNull);
    },
  );

  test(
    'opposite direction and temporary return leg invalidate old instructions',
    () {
      final reversed = journey();
      for (var i = 0; i < 3; i++) {
        final time = i * 500;
        reversed.accept(fix(0, 120 - i * 5, time, heading: 180), time);
        final frame = update(reversed, time);
        if (i == 0) expect(frame!['title'], 'Vérification du cap');
        if (i == 2) {
          expect(frame!['direction'], 'wrong');
          expect(frame['title'], 'Sens opposé');
          expect(frame['urgent'], isTrue);
        }
      }
      final session = journey();
      final request = leave(session);
      expect(update(session, 6000)!['title'], 'Calcul de la liaison');
      expect(session.install(request, link(request), 6100), isTrue);
      final joining = update(session, 6100)!;
      expect(joining['detail'], contains('Liaison'));
      expect(joining['link'], isTrue);
      expect(joining.containsKey('stops'), isFalse);
    },
  );

  test(
    'GPX estimates are identified and arrival suppresses remaining distance',
    () {
      final session = GuideSession(GuideRoute.read(track(named: false)))
        ..accept(fix(0, 60, 0), 0);
      final frame = update(session, 0)!;
      expect(frame['title'], contains('Virage à droite'));
      expect(frame['detail'], contains('tracé GPS'));
      session.accept(fix(898, 700, 78000, heading: 90), 78000);
      final done = update(session, 78000)!;
      expect(done['progress'], 1000);
      expect(done['summary'], isEmpty);
      expect(done['title'], 'Vous êtes arrivé');
      expect(done['direction'], 'finish');
    },
  );
}
