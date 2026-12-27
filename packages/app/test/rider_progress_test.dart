import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/rider/atlas_paper.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/profile/rider/rider_progress.dart';

const _bike = {
  'id': 7,
  'active': true,
  'spec': {
    'brand': 'Honda',
    'model': 'CB500F',
    'cc': 471,
    'year': 2023,
    'tankDl': 171,
    'consumptionDl': 36,
    'fuel': 'E10',
  },
};

RiderJson _ride(int id, {int? event, int? meters, DateTime? day, int? bike}) =>
    {
      'id': id,
      'date': (day ?? DateTime(2025, 6, 6)).millisecondsSinceEpoch,
      'event': event,
      'meters': meters,
      'bike': bike,
    };

RiderProgress _progress(
  List<RiderJson> records, {
  RiderAtlas? atlas = const RiderAtlas(),
  int companions = 0,
  bool garage = false,
  DateTime? now,
}) => RiderProgress.calculate(
  Logbook.fromJson({
    'owner': 1,
    'records': records,
    'bikes': [if (garage) _bike],
    'companions': companions,
  }),
  atlas,
  now ?? DateTime(2026, 6, 6),
);

extension on RiderProgress {
  RiderMedal badge(String title) => medals.singleWhere((m) => m.title == title);
}

void main() {
  test('Flutter embeds the same catalogue and map inks as the website', () {
    for (final (name, embedded) in [
      ('rider_badges', riderCatalogue),
      ('atlas_paper', atlasInks),
    ]) {
      final source = File('assets/ride_map/$name.json').readAsStringSync();
      expect(
        embedded,
        jsonDecode(source),
        reason: 'Regenerate $name with build_runner',
      );
    }
  });

  test(
    'Le bilan attribue chaque badge au bon trajet même entre deux étapes',
    () {
      final book = Logbook.local(1, [
        _ride(1, day: DateTime(2026, 1, 1), event: 7, meters: 90000),
        _ride(-2, day: DateTime(2026, 1, 2), meters: 10000),
        _ride(3, day: DateTime(2026, 1, 3), event: 7, meters: 12000),
        _ride(4, day: DateTime(2026, 1, 4), event: 8, meters: 900000),
      ]);
      Iterable<String> titles(List<int> ids) => RiderProgress.earnedOn(
        book,
        const RiderAtlas(),
        ids,
      ).map((m) => m.title);
      final event = titles([1, 3]);
      expect(event, contains('Premiers tours'));
      expect(event, isNot(contains('La centaine')));
      expect(event, isNot(contains('Grand tourisme')));
      expect(titles([-2]), containsAll(['À mon rythme', 'La centaine']));
      expect(titles([4]), contains('Grand tourisme'));
      expect(titles([42]), isEmpty);
      final partial = Logbook.local(1, [
        _ride(-1, day: DateTime(2025)),
        _ride(-2, day: DateTime(2026), meters: 100000),
      ]);
      expect(
        RiderProgress.earnedOn(partial, null, [-2]).map((m) => m.title),
        isNot(contains('La centaine')),
      );
    },
  );

  test(
    'Discovery progress and incomplete local scores explain the next step',
    () {
      final local = RiderProgress.calculate(
        Logbook.local(1, [_ride(-1)]),
        null,
        DateTime(2026),
        localOnly: true,
      );
      expect(local.badge('Carnet d’entretien').count, isNull);
      expect(local.badge('Clés en main').count, isNull);
      expect(local.provisional(), contains('privées'));
      expect(
        local.provisional(local.badge('Grand tourisme')),
        contains('distances'),
      );
      expect(local.badge('Au sommet').place, PlaceKind.pass);
      expect(local.badge('Col favori').place, PlaceKind.pass);
      expect(local.badge('Triple sommet').place, PlaceKind.pass);
      expect(local.nextFor(local.badge('Premiers tours'))?.remaining, 9);
      expect(local.badge('Premiers tours').remaining, 0);
    },
  );

  test('Maintenance uses the most complete log, including a sold bike', () {
    final p = RiderProgress.calculate(
      Logbook.fromJson({
        'owner': 1,
        'records': [],
        'companions': 0,
        'bikes': [
          {..._bike, 'services': 1},
          {..._bike, 'id': 8, 'active': false, 'archived': true, 'services': 3},
        ],
      }),
      const RiderAtlas(),
      DateTime(2026),
    );
    final badge = p.badge('Carnet d’entretien');
    expect((p.serviceBike?.id, badge.count, badge.earned), (8, 3, true));
    expect(p.provisional(badge), isNull);
  });

  test('Le carnet vide commence au niveau 1 sans badges ni XP', () {
    final p = _progress([], atlas: null);
    expect(p.medals.map((m) => m.title).toSet(), hasLength(65));
    expect(p.medals, hasLength(65));
    expect((p.level, p.xp, p.unlocked, p.pending), (1, 0, 0, false));
    expect(p.fraction, 0);
    expect(p.nextXp, greaterThan(0));
    for (final m in p.medals) {
      expect(m.tier, inInclusiveRange(1, 4));
      expect(m.target, greaterThan(0));
      expect(m.xp, greaterThan(0));
    }
  });

  test(
    'Le seuil exact change le niveau et la suggestion suit la progression',
    () {
      final today = DateTime(2025, 6, 6);
      final rides = [_ride(1, meters: 99999)];
      final first = _progress(rides, now: today);
      expect(
        (first.level, first.xp, first.nextXp, first.fraction),
        (2, 50, 125, 0.0),
      );
      expect(first.closest?.title, 'La centaine');
      final refresh = _progress(rides, now: today);
      expect(refresh.xp, first.xp);
      final achieved = _progress([_ride(1, meters: 100000)], now: today);
      expect(achieved.xp, 75);
      expect(achieved.fraction, closeTo(1 / 3, 1e-6));
      expect(achieved.closest?.earned, isFalse);
    },
  );

  test('Les huit anciens badges gardent leurs conditions exactes', () {
    final rides = [
      _ride(1, meters: 999999),
      for (var i = 2; i < 10; i++) _ride(i),
    ];
    final before = _progress(rides, companions: 4, now: DateTime(2026, 6, 5));
    expect(before.badge('Grand tourisme').count, 999);
    expect(before.badge('Grand tourisme').fraction, closeTo(.999, .0001));
    expect(before.closest?.title, 'Grand tourisme');
    for (final title in [
      'Grand tourisme',
      'Premier anniversaire',
      'Habitué du club',
      'En bonne compagnie',
    ]) {
      expect(before.badge(title).earned, isFalse, reason: title);
    }
    final p = _progress(
      [...rides, _ride(-1, meters: 1)],
      companions: 5,
      atlas: RiderAtlas(
        visits: {
          (kind: PlaceKind.country, name: 'France', point: null): {1},
          (kind: PlaceKind.country, name: 'Italie', point: null): {-1},
          (kind: PlaceKind.pass, name: 'Granier', point: (5.91, 45.48)): {1},
          for (final name in ['Isère', 'Savoie', 'Ain'])
            (kind: PlaceKind.department, name: name, point: null): {1},
        },
      ),
    );
    for (final title in [
      'Premiers tours',
      'En bonne compagnie',
      'Au sommet',
      'Curiosité locale',
      'Grand tourisme',
      'Sans frontières',
      'Habitué du club',
      'Premier anniversaire',
    ]) {
      expect(p.badge(title).earned, isTrue, reason: title);
    }
    expect(p.badge('Passeport').earned, isFalse);
    expect(p.badge('Double jeu').earned, isTrue);
    expect(p.level, greaterThan(1));
    expect(p.fraction, inInclusiveRange(0, 1));
    expect(p.nextXp, greaterThan(p.xp));
  });

  test('Les étapes partagent leurs pays et ne multiplient pas les cols', () {
    final legs = [for (var i = 1; i <= 3; i++) _ride(i, event: 8)];
    RiderAtlas atlas(Set<int> ids) => RiderAtlas(
      visits: {
        (kind: PlaceKind.pass, name: 'Granier', point: (5.91, 45.48)): ids,
        (kind: PlaceKind.country, name: 'France', point: null): {1},
        (kind: PlaceKind.country, name: 'Italie', point: null): {3},
      },
    );
    final p = _progress(legs, atlas: atlas({1, 2, 3}));
    expect(p.badge('Passeport').earned, isTrue);
    expect(p.badge('Deuxième étape').earned, isTrue);
    expect(p.badge('De halte en halte').count, 1);
    expect(p.badge('Habitué du club').count, 1);
    expect(p.badge('Col favori').count, 1);
    expect(p.badge('Col favori').earned, isFalse);
    final more = _progress([
      ...legs,
      _ride(-1),
      _ride(4),
    ], atlas: atlas({1, 2, 3, -1, 4}));
    expect(more.badge('Col favori').earned, isTrue);
  });

  test('Un atlas en attente ou incomplet conserve les acquis du carnet', () {
    final rides = [_ride(1)];
    final loading = _progress(rides, atlas: null);
    expect(loading.pending, isTrue);
    expect(loading.badge('Au sommet').count, isNull);
    expect(loading.badge('Premiers tours').earned, isTrue);
    final partial = _progress(rides, atlas: const RiderAtlas(uncharted: 1));
    expect(partial.partial, isTrue);
    expect(partial.pending, isFalse);
    expect(partial.badge('Au sommet').count, isNull);
    expect(partial.xp, loading.xp);
  });

  test('Les saisons et la moto associée comptent réellement', () {
    final rides = [
      for (final m in [12, 1, 3, 9]) _ride(m, day: DateTime(2025, m)),
    ];
    final before = _progress(rides, garage: true);
    expect(before.badge('Quatre saisons').earned, isFalse);
    expect(before.badge('En tandem').earned, isFalse);
    final after = _progress([...rides, _ride(6, bike: 7)], garage: true);
    expect(after.badge('Quatre saisons').earned, isTrue);
    expect(after.badge('En tandem').earned, isTrue);
    expect(_progress([_ride(6, bike: 7)]).badge('En tandem').earned, isFalse);
  });

  test('Le niveau maximal garde une jauge pleine et chaque gain unique', () {
    RiderJson leg(int id, int? event) => _ride(
      id,
      event: event,
      meters: 250000,
      bike: 7,
      day: DateTime(2014, 1 + (event ?? -id) % 144),
    );
    final p = _progress(
      [
        for (var i = 1; i <= 200; i++) ...[leg(i, i), leg(i + 200, i)],
        for (var i = 1; i <= 100; i++) leg(-i, null),
      ],
      companions: 60,
      garage: true,
      atlas: RiderAtlas(
        visits: {
          for (var i = 1; i <= 60; i++)
            (kind: PlaceKind.department, name: 'D$i', point: null): {i, -1},
          for (var i = 1; i <= 50; i++)
            (kind: PlaceKind.pass, name: 'Col $i', point: (6.0, 45 + i / 100)):
                {i, -1, -2},
          for (var i = 1; i <= 10; i++)
            (kind: PlaceKind.country, name: 'P$i', point: null): {i, -1},
        },
      ),
    );
    final earned = p.medals.where((m) => m.earned);
    expect(p.unlocked, earned.length);
    expect(p.xp, earned.fold<int>(0, (total, m) => total + m.xp));
    expect(p.level, 20);
    expect(p.nextXp, isNull);
    expect(p.fraction, 1);
  });
}
