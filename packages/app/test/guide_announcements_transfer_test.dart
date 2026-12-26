import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'navigation_test.dart' show fix, journey, p;

void main() {
  const codec = StandardMessageCodec();

  GuideAnnouncements handoff(GuideAnnouncements source, int sent, int now) {
    final wire = codec.encodeMessage(source.checkpoint(sent));
    return GuideAnnouncements()..restore(codec.decodeMessage(wire) as Map, now);
  }

  String? announce(
    GuideAnnouncements voice,
    int now, {
    String id = 'road',
    double? at,
    double east = 0,
  }) {
    final session = journey()..accept(fix(0, 60, now), now);
    final scene = GuideScene(
      alerts: [
        GuideAlert(
          id,
          'Prudence',
          'Détail privé',
          Icons.warning_rounded,
          speech: 'Gravillons',
          roadPass: at == null ? null : (at: at, point: p(east, 60)),
        ),
      ],
    );
    return voice.next(
      session,
      scene,
      now,
      options: const GuideOptions(alertsOnly: true),
    );
  }

  test('le transfert conserve les silences sans prolonger les délais', () {
    final voice = GuideAnnouncements();
    expect(announce(voice, 0), 'Gravillons');
    final background = handoff(voice, 1000, 2000);
    expect(announce(background, 7999, id: 'group'), isNull);
    expect(announce(background, 8000, id: 'group'), 'Gravillons');
    final restored = handoff(background, 9000, 12000);
    expect(announce(restored, 16000, id: 'group'), isNull);
    expect(announce(restored, 899999), isNull);
    expect(announce(restored, 900000), 'Gravillons');
    final state = restored.checkpoint(900001).toString();
    expect(state, isNot(contains('Gravillons')));
    expect(state, isNot(contains('Détail privé')));
  });

  test('une manoeuvre en cours reste prioritaire après détachement', () {
    final session = journey()..accept(fix(0, 60, 0), 0);
    final voice = GuideAnnouncements();
    expect(voice.repeat(session, 0), isNotNull);
    final restored = handoff(voice, 100, 3000);
    expect(announce(restored, 6499), isNull);
    expect(announce(restored, 6500), 'Gravillons');
  });

  test('un nouveau passage reste distinct de la fin de la même zone', () {
    final voice = GuideAnnouncements();
    expect(announce(voice, 0, at: 100), 'Gravillons');
    final restored = handoff(voice, 500, 3000);
    expect(announce(restored, 9000, at: 600), isNull);
    expect(announce(restored, 10000, at: 910, east: 400), isNull);
    expect(announce(restored, 11000, at: 910, east: 10), 'Gravillons');
  });

  test('un état invalide, périmé ou trop grand ne bloque pas la voix', () {
    final voice = GuideAnnouncements()
      ..restore({
        'quietUntil': 10000000,
        'spoken': [
          ['road', 0],
          ['road', 100000000],
          ['road', 45, 50.0, double.nan, 0],
          ['road', 45, -1, 0, 0],
          null,
          for (var i = 0; i < 250; i++) ['extra-$i', 4300],
        ],
      }, 0);
    expect(voice.checkpoint(0)['spoken'] as List, hasLength(123));
    expect(announce(voice, 0), 'Gravillons');
    expect(voice.checkpoint(900000), isEmpty);
    voice.restore({}, 2000);
    expect(voice.checkpoint(2000), isEmpty);
  });
}
