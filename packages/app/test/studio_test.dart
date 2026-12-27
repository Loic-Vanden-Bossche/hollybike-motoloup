import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/journey/utils/replay_memories.dart';
import 'package:hollybike/journey/roadbook/roadbook_service.dart';
import 'package:hollybike/journey/type/ride_stage.dart';

import '../tool/studio/pass.dart';

void main() {
  final pass = Pass(File('tool/studio/data/galibier.json').readAsStringSync());
  test(
    'La navigation et le roadbook suivent le même itinéraire alpin',
    () async {
      final recording = pass.recording(0);
      final track = jsonDecode(prepareReplay(recording));
      expect(publishedRoadbook(recording), isNotNull);
      expect(pass.route.length, closeTo(65162, 140));
      expect(
        pass.route.cues.any(
          (c) => c.road == 'Route du Galibier' && c.at == pass.turnAt,
        ),
        isTrue,
      );
      expect(pass.coordinates.length, pass.elapsed.length);
      expect(stageSeconds(track), closeTo(pass.duration, 6));
      expect(track['schedule'].length, 6);
      expect(track['metrics'].length, greaterThanOrEqualTo(3));
      expect(RideStage.current(await pass.details())?.end, 'Valloire');
      final report = (await pass.debrief(pass.journey.id)).first;
      expect(report.distance, pass.journey.totalDistance);
      expect(report.moving! + report.stopped!, pass.duration);
      expect(report.sectors.reduce((a, b) => a + b), report.turns);
      expect(report.left! + report.right!, report.turns);
    },
  );
  test(
    'Les trois souvenirs et les cinq compagnons peuvent être relus',
    () async {
      final track = prepareReplay(pass.recording(0));
      final photos = photoStops((track, pass.album));
      expect(photos.length, 3);
      expect(photos[1], closeTo(.693, .002));
      expect(photos[4], closeTo(.366, .002));
      expect(photos[2], closeTo(.441, .002));
      expect(
        photos[2]! - photos[4]!,
        greaterThan(.065),
        reason: 'Les vignettes seraient regroupées dans la relecture.',
      );
      for (final image in pass.album) {
        expect(
          File('tool/studio/data/${image.key}.jpg').lengthSync(),
          greaterThan(10000),
        );
      }
      final people = await pass.getParticipations(1, 0, 30);
      expect(people.items.length, 6);
      for (final rider in people.items) {
        final points = prepareCompanion(pass.recording(rider.user.id - 1));
        expect(points.length, 1024);
        expect(points.first.last, lessThan(points.last.last));
      }
    },
  );
  test('Les six portraits correspondent aux positions et aux traces', () async {
    final bytes = [
      for (int i = 0; i < riders.length; i++)
        File('tool/studio/data/rider$i.jpg').readAsBytesSync(),
    ];
    expect(bytes.map(base64Encode).toSet().length, 6);
    final crew = Crew(pass, bytes);
    addTearDown(crew.updates.close);
    crew.publish(0);
    final before = crew.state.userPositions;
    crew.publish(16);
    final after = crew.state.userPositions;
    for (int i = 0; i < 6; i++) {
      final rider = crew.getPositionUser(after[i]);
      final picture = crew.getUserPicture(rider);
      expect(picture.image, bytes[i]);
      expect(picture.picturePath, pass.user(i).profilePicture);
      expect(picture.picturePath, endsWith('/avatar/$i'));
      expect(before[i].latitude == after[i].latitude, i == 0);
      expect(after[i].speed == 0, i == 0);
    }
  });
  test('La descente enchaîne les virages sans perdre le tracé', () {
    final session = GuideSession(pass.route);
    double at = 48292;
    final turns = <String>[];
    for (int i = 0; i <= 100; i++) {
      final time = i * 500;
      final v = pass.speed[pass.index(at)].clamp(6.1, 14.0);
      final heading =
          pass.route.point(at - 5).heading(pass.route.point(at + 5)) % 360;
      expect(
        session.accept(
          GuideFix(pass.route.point(at), time, 3, v, heading),
          time,
        ),
        isTrue,
      );
      expect(session.deviated, isFalse);
      final direction = session.next.direction.name;
      if (turns.isEmpty || turns.last != direction) turns.add(direction);
      at += v * .5;
    }
    expect(turns.take(4), ['sharpRight', 'left', 'sharpLeft', 'right']);
  });
  test('La météo suit la progression, les pauses et la montée vers le col', () {
    final data = pass.forecastPlan();
    final stops = data['stops'] as List;
    expect(stops.length, 7);
    expect(
      data['start'],
      greaterThan(DateTime.now().millisecondsSinceEpoch ~/ 1000),
    );
    expect(data['start'], (pass.roadbook['doc']['start'] as int) ~/ 1000);
    expect(pass.duration % 60, 0);
    expect(stops.first['seconds'], 0);
    expect(stops.last['seconds'], pass.duration);
    for (int i = 1; i < stops.length; i++) {
      expect(stops[i]['seconds'], greaterThan(stops[i - 1]['seconds']));
    }
    expect(
      stops[4]['hours']['temperature_2m'][4],
      lessThan(stops.first['hours']['temperature_2m'][4]),
    );
  });
  test('Les sources de production ne référencent pas le studio', () async {
    await for (final f in Directory('lib').list(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        expect(
          await f.readAsString(),
          isNot(contains('tool/studio/')),
          reason: f.path,
        );
      }
    }
  });
}
