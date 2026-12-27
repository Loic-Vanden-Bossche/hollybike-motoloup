import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_auto.dart';
import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_notification.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/positions/background/service_guide.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'guide_conditions_test.dart' as feed;
import 'navigation_test.dart' show fix, journey, leave, link, p;

void main() {
  test('Android Auto sends geometry per leg and silent live positions between cards', () {
    final frames = GuideNotificationFrames();
    final rider = journey()..accept(fix(3, 60, 1000), 1000);
    final updates = <Map>[];
    Map? publish(int now, {bool online = true, bool map = true}) => frames.next(
      rider,
      GuideScene.read(rider, now),
      now,
      voice: false,
      discreet: true,
      online: online,
      autoMap: map,
      onMapOnly: updates.add,
    );
    expect(publish(1000), isNot(contains('auto')));
    frames.project(true);
    final first = publish(1000)!;
    final data = first['auto'] as Map;
    expect(first['detail'], isNot(contains('D 912')));
    expect(data['private'], isFalse);
    expect(data['online'], isTrue);
    expect(data['fixTime'], 1000);
    expect(
      data['route'],
      rider.current.path.map((x) => x.coordinates).toList(),
    );
    expect((data['position'] as List).first, closeTo(p(0, 60).x, .000001));
    expect(data['speed'], 12);
    expect(data['bearing'], closeTo(0, 0.01));
    expect(data['progress'], closeTo(60 / rider.current.length, .001));
    expect(data['turn'], 'Tournez à droite');
    expect(data['road'], 'D 912');
    expect(data['nextDirection'], 'circle');
    expect(data['nextTurn'], 'Au giratoire');
    expect(data['nextMeters'], closeTo(500, .1));
    expect(data['remainingSeconds'], greaterThan(0));
    rider.accept(fix(0, 70, 2000), 2000);
    expect(publish(2000), isNull);
    expect(updates.single['turnMeters'], closeTo(230, .1));
    expect(updates.single, isNot(contains('route')));
    expect(publish(2000), isNull);
    expect(updates.length, 1);
    expect(publish(2000, online: false)!['auto']['online'], isFalse);
    final private = publish(2000, map: false)!['auto'] as Map;
    expect(private['private'], isTrue);
    expect(private['online'], isFalse);
    for (final key in ['route', 'position', 'road', 'markers', 'bearing']) {
      expect(private, isNot(contains(key)));
    }
    expect(private['turn'], data['turn']);
    expect(publish(2000)!['auto'], contains('route'));
    final lost = publish(13000)!['auto'] as Map;
    for (final key in [
      'position',
      'turn',
      'nextTurn',
      'fixTime',
      'speed',
      'bearing',
      'remainingSeconds',
    ]) {
      expect(lost, isNot(contains(key)));
    }
    frames.project(false);
    expect(publish(13000), isNot(contains('auto')));
    frames.project(true);
    expect(publish(13000)!['auto'], contains('route'));
  });

  test('Android Auto only announces arrival when the phone confirms it', () {
    final frames = GuideNotificationFrames()..project(true);
    final rider = journey()..accept(fix(840, 700, 1000, heading: 90), 1000);
    double progress(int now) =>
        (frames.next(
                  rider,
                  GuideScene.read(rider, now),
                  now,
                  voice: false,
                  discreet: true,
                  force: true,
                )!['auto']
                as Map)['progress']
            as double;
    rider.accept(fix(928, 700, 8000, heading: 90), 8000);
    expect(rider.at, closeTo(rider.current.length, .01));
    expect(rider.arrived, isFalse);
    expect(progress(8000), lessThan(1.0));
    rider.accept(fix(906, 700, 10000, heading: 90), 10000);
    expect(rider.arrived, isTrue);
    expect(progress(10000), 1.0);
  });

  test('Android Auto drops stale cues and changes route on a return leg', () {
    final frames = GuideNotificationFrames()..project(true);
    final rider = journey();
    Map publish(int now) =>
        frames.next(
              rider,
              GuideScene.read(rider, now),
              now,
              voice: false,
              discreet: false,
            )!['auto']
            as Map;
    expect(publish(0), contains('route'));
    final request = leave(rider);
    final lost = publish(6000);
    expect(lost, isNot(contains('turn')));
    expect(lost, isNot(contains('nextDirection')));
    expect(lost, isNot(contains('road')));
    expect(rider.install(request, link(request), 6000), isTrue);
    expect(
      publish(6000)['route'],
      rider.current.path.map((x) => x.coordinates).toList(),
    );
  });

  test('Android Auto bounds a dense GPX, preserves corners and anonymizes the crew', () {
    final route = GuideRoute.read({
      'points': [
        for (var i = 0; i < 12000; i++)
          [...p(i == 6 ? 15 : 0, i).coordinates, i.toDouble()],
      ],
    });
    final rider = GuideSession(route)
      ..accept(fix(0, 60, 1000, speed: double.nan), 1000);
    final frames = GuideNotificationFrames()..project(true);
    final group = GuideScene(
      connected: true,
      riders: [
        for (var i = 0; i < 30; i++)
          (
            member: RideMember.fromJson({
              'id': i,
              'name': 'Privé',
              'organizer': false,
              'pace': 'main',
              'duty': 'rider',
              'attendance': 'here',
            }),
            time: 1000,
            point: p(0, 85 + i),
          ),
      ],
    );
    final data =
        frames.next(rider, group, 1000, voice: false, discreet: true)!['auto']
            as Map;
    final line = data['route'] as List;
    expect(line, hasLength(5000));
    expect(line.first, route.path.first.coordinates);
    expect(line.last, route.path.last.coordinates);
    expect(line.any((row) => row.first == p(15, 6).x), isTrue);
    expect(data['markers'], hasLength(16));
    expect(data.toString(), isNot(contains('Privé')));
    expect(data, isNot(contains('speed')));
    final updates = <Map>[];
    expect(
      frames.next(
        rider,
        const GuideScene(),
        1001,
        voice: false,
        discreet: true,
        onMapOnly: updates.add,
      ),
      isNull,
    );
    expect(updates.single['markers'], isEmpty);
  });

  test(
    'A stationary rider gets anonymous role, help and regroup updates once',
    () {
      final frames = GuideNotificationFrames()..project(true);
      final rider = journey()..accept(fix(0, 60, 1000), 1000);
      final updates = <Map>[];
      RideMember member(int id, String duty, [String? signal]) =>
          RideMember.fromJson({
            'id': id,
            'name': 'Privé',
            'organizer': false,
            'pace': 'main',
            'duty': duty,
            'attendance': 'here',
            'signal': signal,
          });
      final members = [
        member(1, 'lead'),
        member(2, 'sweep'),
        member(3, 'rider', 'mechanical'),
        member(4, 'rider', 'meet'),
        member(5, 'rider', 'pause'),
      ];
      Map? publish(int north, {bool connected = true, bool help = true}) =>
          frames.next(
            rider,
            GuideScene(
              hasCrew: true,
              connected: connected,
              riders: [
                for (final m in members)
                  (member: m, time: 1000, point: p(m.id, north)),
              ],
              signals: members.sublist(help ? 2 : 3),
            ),
            1000,
            voice: false,
            discreet: true,
            onMapOnly: updates.add,
          );
      final data = publish(80)!['auto'] as Map;
      expect(data.toString(), isNot(contains('Privé')));
      expect((data['markers'] as List).map((r) => r.last), [
        'help',
        'lead',
        'sweep',
        'meet',
        'pause',
      ]);
      expect(data['live']['riders'], 5);
      expect(data['live']['help'], 1);
      expect(data['live']['lead'], isTrue);
      expect(data['live']['sweep'], isTrue);
      expect(publish(80), isNull);
      expect(updates, isEmpty);
      expect(publish(100), isNull);
      expect(updates.single['markers'].first, [
        ...p(3, 100).coordinates,
        'help',
      ]);
      expect(updates.single, isNot(contains('route')));
      publish(100);
      expect(updates, hasLength(1));
      publish(100, help: false);
      expect(updates.last['live']['help'], 0);
      expect(updates.last['markers'].last.last, 'rider');
      publish(100, connected: false, help: false);
      expect(updates.last['markers'], isEmpty);
      expect(updates.last['live']['riders'], 0);
      expect(updates.last['live']['connected'], isFalse);
    },
  );

  test(
    'Background maps update hazards, forecast and stops without phone pins',
    () async {
      final now = feed.now;
      final rider = GuideSession(
        feed.route(
          stops: [
            {'meters': 1200, 'name': 'Belvédère', 'pause': 5},
            {'meters': 2400, 'name': 'Relais', 'kind': 'fuel'},
          ],
        ),
      )..accept(GuideFix(feed.point(0), now, 3, 10, 0), now);
      final service = GuideConditionsService(
        feed.TestBulletin([feed.notice('works', 700)]),
        client: MockClient((r) async => feed.weatherResponse(r)),
      );
      addTearDown(service.close);
      final auto = GuideAuto();
      Map? read(GuideScene scene, {bool map = true, bool fresh = true}) =>
          auto.read(
            rider,
            scene,
            now,
            map: map,
            online: true,
            fresh: fresh,
            card: false,
          );
      final before = read(const GuideScene(loading: true))!;
      expect(before['live']['loading'], isTrue);
      final conditions = await service.load(rider, now, weather: true);
      final scene = GuideScene.read(
        rider,
        now,
        conditions: conditions,
        weatherEnabled: true,
        includePins: false,
      );
      expect(scene.pins, isEmpty);
      final data = read(scene)!;
      final live = data['live'] as Map;
      expect(live['weather'], '14 °C · Éclaircies');
      expect(live['traffic'], 1);
      expect(live['stop'], contains('Belvédère'));
      expect(live['fuelStop'], contains('Relais'));
      expect(
        (live['pins'] as List).map((r) => r.last),
        containsAll(['traffic', 'weather', 'stop', 'fuel']),
      );
      expect(read(scene), isNull);
      final lost = read(scene, fresh: false)!['live'];
      expect(lost['pins'], isEmpty);
      expect(lost, isNot(contains('weather')));
      expect(lost, isNot(contains('fuelStop')));
      const notice = GuideAlert(
        '1',
        'Besoin d’essence',
        'Privé',
        Icons.groups_rounded,
        urgent: true,
        sound: GuideSound.group,
      );
      const group = GuideScene(alerts: [notice, notice]);
      final alerted = read(group)!;
      expect(alerted['live']['alerts'], ['Besoin d’essence']);
      expect(alerted.toString(), isNot(contains('Privé')));
      expect(read(group, map: false)!, isNot(contains('live')));
    },
  );

  test('Headless projection reconnects without requiring the phone or online tiles', () async {
    final events = <Map>[];
    final rider = journey()..accept(fix(0, 60, 1000), 1000);
    final transfer = GuideTransfer().save(rider, const GuideOptions(), false);
    final service = ServiceGuide('ride', transfer, (event, data) async {
      expect(event, 'guideFrame');
      events.add(data);
    }, clock: () => 1000);
    addTearDown(service.dispose);
    expect(events.single['frame'], isNot(contains('auto')));
    await service.action('autoOn');
    expect(events.last['frame']['auto']['route'], isNotEmpty);
    expect(events.last['frame']['auto']['online'], isFalse);
    expect(service.snapshot(), isNot(contains('auto')));
    await service.action('autoOff');
    await service.action('autoOn');
    expect(events, hasLength(3));
    expect(events.last['frame']['auto']['route'], isNotEmpty);
  });

  test('Auto privacy is independent of handset notification privacy', () {
    const defaults = GuideOptions();
    expect(defaults.autoMap && defaults.discreet, isTrue);
    final choice = defaults
        .copyWith(autoMap: false, discreet: false)
        .withSound(GuideSound.weather, false);
    final saved = GuideOptions.read(choice.toJson());
    expect(saved.autoMap, isFalse);
    expect(saved.discreet, isFalse);
    expect(GuideOptions.read({}).autoMap, isTrue);
  });
}
