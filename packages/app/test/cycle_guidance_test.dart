import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/practice/sections.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/journey/navigation/cycle_guidance.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/roadbook/cycle_places.dart';
import 'package:hollybike/journey/utils/replay_track.dart';

void main() {
  const track = {
    'points': [
      [5, 45, 0],
      [5.01, 45, 800],
      [5.02, 45, 1600],
    ],
    'activity': 'gravel',
    'kph': 12,
    'metrics': [
      {
        'label': 'Altitude',
        'values': [100, 145, 112],
      },
    ],
  };
  test('La reprise et le retour sur la trace gardent le profil vélo', () {
    final route = GuideRoute.restore(GuideRoute.read(track).checkpoint());
    expect(route.activity, 'gravel');
    expect(route.kph, 12);
    expect(route.elevation!.at(0, 1600).climb, 45);
    expect(route.elevation!.at(1200, 1600).climb, isNull);
    expect(CycleElevation.read([null, 134]), isNull);
    final request = ReturnRequest(
      route.path.first,
      route.path.last,
      1600,
      route,
    );
    expect(request.body, containsPair('activity', 'gravel'));
    expect(request.body, containsPair('kph', 12.0));
    expect(stageSeconds(track), 480);
    expect(stageSeconds({'points': track['points']}), 115);
    expect(
      stageSeconds({
        ...track,
        'times': [0, 110000, 300000],
      }),
      300,
    );
  });
  test('Vélo poussé et GPS absent gardent les commandes verrouillées', () {
    final session = GuideSession(GuideRoute.read(track));
    const point = Location(5, 45);
    expect(session.controlsLocked(0), isTrue);
    void sample(int time, double speed) {
      expect(session.accept(GuideFix(point, time, 4, speed, 0), time), isTrue);
    }

    for (var t = 0; t <= 4000; t += 1000) {
      sample(t, 1.1);
    }
    expect(session.controlsLocked(4000), isTrue);
    for (var t = 5000; t <= 8000; t += 1000) {
      sample(t, 0);
    }
    expect(session.controlsLocked(8000), isFalse);
    expect(session.controlsLocked(19000), isTrue);
    sample(20000, 0);
    expect(session.controlsLocked(20000), isTrue);
  });
  test('Les choix du compteur survivent aux changements de voix', () {
    final saved = const GuideOptions()
        .copyWith(cycleSport: true, vibrate: true)
        .withSound(GuideSound.weather, false)
        .toJson();
    final restored = GuideOptions.read(saved);
    expect(restored.cycleSport && restored.vibrate, isTrue);
    expect(restored.allows(GuideSound.weather), isFalse);
    expect(GuideOptions.read({}).vibrate, isFalse);
  });
  test('Le ravitaillement suit le sens de la trace et exclut le carburant', () {
    final stops = rankCyclePlaces((
      [
        [5, 45],
        [5.02, 45],
      ],
      [
        {
          'name': 'Pompe',
          'point': [5.018, 45],
          'category': 'pump',
        },
        {
          'name': 'Pompe à essence',
          'point': [5.011, 45],
          'category': 'fuel',
        },
        {
          'name': 'Abri éloigné',
          'point': [6, 45],
          'category': 'shelter',
        },
        {
          'name': 'Fontaine',
          'point': [5.001, 45],
          'category': 'water',
        },
      ],
    ));
    expect(stops.map((s) => s.place['name']), ['Fontaine', 'Pompe']);
  });
  test(
    'Les sections conservent leurs abonnements et la pratique de la sortie',
    () {
      final section = ClubSection({
        'id': 8,
        'name': 'Nature',
        'activities': ['gravel', 'mtb'],
        'subscribed': false,
      });
      expect(section.subscribed, isFalse);
      final initial = MinimalEvent.empty();
      expect(initial.activity, 'moto');
      final e = initial.copyWith(
        activity: section.disciplines.last,
        sectionId: section.id,
      );
      final restored = MinimalEvent.fromJson(jsonDecode(jsonEncode(e)));
      expect(restored.activity, 'mtb');
      expect(restored.sectionId, 8);
    },
  );
}
