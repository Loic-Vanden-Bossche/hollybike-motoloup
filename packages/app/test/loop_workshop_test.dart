import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/journey/loops/collections.dart';
import 'package:hollybike/journey/loops/models.dart';
import 'package:hollybike/journey/loops/return_review.dart';
import 'package:hollybike/journey/loops/slots.dart';
import 'package:hollybike/journey/loops/workshop.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/pack.dart' show Endpoint;
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart' show ListenableProvider;

import 'event/visual_helpers.dart';

const start = LoopPlace('Belvédère du Lac', [6.1, 45.1], 'view');
const pass = LoopPlace('Col des Ardoises', [6.21, 45.24], 'pass');
const town = LoopPlace('Hameau des Bruyères', [6.17, 45.14], 'village');
final day = DateTime(2026, 12, 30, 15);
final stamp = day.millisecondsSinceEpoch;

List<Point> loop(double width) => [
  for (var i = 0; i < 101; i++)
    if (i == 100)
      start.point
    else
      [
        6.1 +
            width *
                (math.cos(i * math.pi / 50) -
                    1 +
                    .21 * math.sin(i * math.pi / 8)),
        45.1 +
            .16 * math.sin(i * math.pi / 50) +
            .019 * math.sin(i * math.pi / 5),
      ],
];

Json choice(String name, int min, int meters) => {
  'name': name,
  'arrival': stamp + (min + 30) * 60000,
  'meters': meters,
  'seconds': min * 60,
  'spare': 150 - min,
  'compatible': min <= 135,
  'legs': [
    {
      'shape': loop(min / 500),
      'junctions': [],
      'meters': meters,
      'seconds': min * 60,
    },
  ],
  'issues': [if (min > 135) 'Marge insuffisante'],
  'detail': 'Routes sinueuses · Hors péages et autoroutes',
};

OfflineLibrary _library(Endpoint api) {
  final library = OfflineLibrary(
    api: api,
    directory: () async => Directory.systemTemp,
    live: () async => false,
    session: (
      host: 'https://club.example',
      deviceId: 'phone',
      email: 'alex@example.org',
    ),
  );
  addTearDown(library.dispose);
  return library;
}

Future<GlobalKey> _open(WidgetTester t, Widget home) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.reset);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: HollyTheme.dark,
        debugShowCheckedModeBanner: false,
        home: home,
      ),
    ),
  );
  await t.pumpAndSettle();
  return key;
}

Future<void> _tap(WidgetTester t, String label) async {
  final text = find.text(label);
  if (text.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      text,
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 12,
    );
  }
  await t.ensureVisible(text);
  await t.pumpAndSettle();
  await t.tap(text);
  await t.pumpAndSettle();
}

void main() {
  loadVisualFonts();

  test('Le lendemain est possible sans appliquer un filtre moto au vélo', () {
    final overnight = LoopDraft(
      start: start,
      departure: day,
      deadline: day.add(const Duration(hours: 11)),
      cycle: const CycleProfile(activity: 'gravel'),
      budget: 1,
      tailwind: true,
      trailPercent: 40,
    );
    expect(overnight.error, isNull);
    expect(overnight.available, 615);
    expect(overnight.body().containsKey('budget'), isFalse);
    expect(overnight.body()['tailwind'], isTrue);
    expect(
      timeLabel(overnight.deadline.millisecondsSinceEpoch, reference: stamp),
      contains('31/12'),
    );
    final invalid = LoopDraft(
      start: start,
      departure: day,
      deadline: day.add(const Duration(minutes: 40)),
    );
    expect(invalid.error, contains('pauses'));
    expect(invalid.pause, 30);
  });

  test('La boucle conserve ses étapes et sa durée dans le guidage', () {
    final draft = LoopDraft(
      start: start,
      departure: day,
      deadline: day.add(const Duration(hours: 3)),
      via: const [pass],
    );
    final item = LoopChoice.read({
      ...choice('A', 100, 90000),
      'legs': [
        {
          'shape': [start.point, pass.point],
          'seconds': 2400,
        },
        {
          'shape': [pass.point, town.point, start.point],
          'seconds': 3600,
        },
      ],
    }, draft);
    final route = GuideRoute.read(jsonDecode(prepareReplay(item.plan.route)));
    expect(route.checkpoints[1].name, pass.name);
    expect(route.checkpoints.last.seconds, 6000);
    expect(
      item.plan.analysis?['deadline'],
      draft.deadline.millisecondsSinceEpoch,
    );
    expect(item.compatible, isTrue);
    expect(
      LoopChoice.read(
        choice('B', 140, 98000),
        LoopDraft(start: start, departure: day, deadline: draft.deadline),
      ).compatible,
      isFalse,
    );
  });

  test('La couverture du revêtement est indépendante du type de voie', () {
    final draft = LoopDraft(
      start: start,
      end: town,
      via: const [start, pass, town],
      cycle: const CycleProfile(activity: 'gravel'),
      departure: day,
      deadline: day.add(const Duration(hours: 3)),
    );
    Json leg(LoopPlace a, LoopPlace b, String surface) => {
      'shape': [a.point, b.point],
      'seconds': 3000,
      'meters': 10000,
      'cycle': {
        'knownPercent': 100,
        'variant': 'direct',
        'terrain': [
          {'from': 0, 'to': 1, 'kind': 'road', 'surface': surface},
        ],
      },
    };
    final item = LoopChoice.read({
      ...choice('A', 100, 20000),
      'knownPercent': 100,
      'legs': [leg(start, pass, 'unknown'), leg(pass, town, 'asphalt')],
    }, draft);
    final route = GuideRoute.read(jsonDecode(prepareReplay(item.plan.route)));
    expect(route.checkpoints.map((stop) => stop.name), [
      'Départ',
      pass.name,
      'Arrivée',
    ]);
    expect(item.plan.analysis?['knownPercent'], 100);
    expect(item.plan.analysis?['surfacePercent'], inInclusiveRange(32, 44));
    expect(item.plan.analysis?['surfaceUnknown'], greaterThan(15000));
    expect(item.plan.analysis?['terrain'].last['to'], 2);
    expect(route.activity, 'gravel');
  });

  test('Une pause prolongée consomme la réserve sans compter un trou GPS', () {
    final route = GuideRoute.read({
      'points': [
        [6.1, 45.1, 0],
        [6.21, 45.24, 18000],
      ],
    });
    final session = GuideSession(route)
      ..returnDeadline = stamp + 60 * 60000
      ..returnMargin = 15
      ..pauseMillis = 120000;
    void stop(int seconds) {
      final time = stamp + seconds * 1000;
      session.accept(GuideFix(route.path.first, time, 4, 0, 0), time);
    }

    for (var i = 0; i < 32; i++) {
      stop(i);
    }
    expect(session.pauseMillis, 90000);
    stop(320);
    expect(session.pauseMillis, 90000);
    final restored = GuideSession.restore(session.plan(), session.checkpoint());
    expect(restored.returnDeadline, session.returnDeadline);
    expect(restored.returnMargin, 15);
    expect(restored.pauseMillis, 90000);
    expect(restored.spareMinutes(stamp + 61 * 60000), -1);
  });

  test('Le carnet incomplet ne comble pas les trous ni le pourcentage', () {
    const plans = [
      [
        [6.0, 45.0],
        [6.02, 45.0],
      ],
    ];
    const traces = [
      [(6.0, 45.0), (6.005, 45.0)],
      [(6.015, 45.0), (6.02, 45.0)],
    ];
    final partial = compareRecorded((
      plans: plans,
      traces: traces,
      complete: false,
    )).single;
    expect(partial.percent, isNull);
    expect(partial.unknown, greaterThan(600));
    expect(partial.lines, hasLength(2));
    expect(
      compareRecorded((plans: plans, traces: traces, complete: true))
          .single
          .percent,
      inInclusiveRange(40, 55),
    );
    expect(
      compareRecorded((plans: plans, traces: [], complete: true))
          .single
          .unknown,
      isNull,
    );
  });

  test('Numérotation et cadrage restent indépendants des calques', () {
    final line = [loop(.15)];
    const size = Size(340, 200);
    final base = PreviewFrame(line, size);
    final compared = PreviewFrame(
      line,
      size,
      markers: [
        start.point,
        [double.nan, 4],
        town.point,
      ],
      history: const [
        [
          [2, 43],
          [2.1, 43.4],
        ],
      ],
    );
    expect(compared.numbered.map((v) => v.$1), [1, 3]);
    expect(compared.numbered.first.$2, base.trace.first.first);
    expect(compared.trace.first, base.trace.first);
    expect(
      PreviewFrame(line, size, compact: true, markers: [start.point]).numbered,
      isEmpty,
    );
  });

  testWidgets(
    'Rentrer avant conserve les paramètres, puis compare les boucles',
    (t) async {
      Json? sent;
      final library = _library((path, [body]) async {
        expect(path, '/roadbooks/loops');
        sent = body as Json;
        return {
          'available': 135,
          'choices': [
            choice('A', 118, 94400),
            choice('B', 131, 106300),
            choice('C', 142, 113400),
          ],
        };
      });
      final key = await _open(
        t,
        LoopWorkshop(
          library: library,
          owner: 3,
          seed: const LoopSeed(start: start),
          now: day,
        ),
      );
      expect(find.text('= 2 h 15 de route'), findsOneWidget);
      await capture(t, key, 'atelier-mobile-boucle');
      await _tap(t, 'Chercher une boucle');
      expect(sent?['pause'], 30);
      expect(sent?['margin'], 15);
      expect(sent?['deadline'], stamp + 180 * 60000);
      expect(find.text('Comparer les boucles'), findsOneWidget);
      await capture(t, key, 'atelier-mobile-choix');
      final b = find.textContaining('B · 17:41');
      await t.tap(b);
      await t.pumpAndSettle();
      await _tap(t, 'Comparer les créneaux');
      expect(
        t.widget<SlotComparison>(find.byType(SlotComparison)).routes.first.name,
        'Boucle B',
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Choisir la boucle B'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('= 2 h 15 de route'), findsOneWidget);
      await _tap(t, 'Revoir la comparaison précédente');
      expect(find.text('Choisir la boucle B'), findsOneWidget);
      await _tap(t, 'Modifier');
    },
  );

  testWidgets(
    'Le nom privé est validé, le retrait et la suppression sont confirmés',
    (t) async {
      final actions = <Json>[];
      final library = _library((path, [body]) async {
        if (body != null) actions.add(body as Json);
        return {
          'collections': [
            if (actions.isNotEmpty && actions.last['action'] != 'delete')
              {
                'id': 5,
                'revision': actions.length,
                'name': actions.last['name'],
                'places': actions.last['places'],
                'shared': false,
              },
          ],
        };
      });
      final key = await _open(t, LoopCollections(library: library, add: pass));
      await _tap(t, 'Nouvelle collection');
      await t.enterText(find.byType(TextFormField), '   ');
      await _tap(t, 'Enregistrer');
      expect(find.text('Donnez un nom à votre collection.'), findsOneWidget);
      expect(actions, isEmpty);
      await t.enterText(find.byType(TextFormField), 'Cols et belvédères');
      await t.pumpAndSettle();
      await capture(t, key, 'atelier-mobile-nom');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(actions.single, {
        'action': 'save',
        'name': 'Cols et belvédères',
        'places': [pass.json()],
      });
      await t.tap(find.byTooltip('Renommer'));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(320, 640);
      t.view.viewInsets = const FakeViewPadding(bottom: 230);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), '  Routes des Alpes  ');
      await _tap(t, 'Enregistrer');
      expect(actions.last['name'], 'Routes des Alpes');
      expect(actions.last['revision'], 1);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Retirer le lieu'));
      await t.pumpAndSettle();
      await _tap(t, 'Annuler');
      expect(actions, hasLength(2));
      await t.tap(find.byTooltip('Supprimer la collection'));
      await t.pumpAndSettle();
      await _tap(t, 'Supprimer');
      expect(actions.last, {'action': 'delete', 'id': 5, 'revision': 2});
    },
  );

  testWidgets('Le lien ne contient que les lieux conservés dans l’aperçu', (
    t,
  ) async {
    Json? sent;
    final library = _library((path, [body]) async {
      sent = body as Json?;
      return {
        'collections': [
          {
            'name': 'Cols et belvédères',
            'id': 5,
            'revision': sent == null ? 1 : 2,
            'shared': sent != null,
            'places': [start.json(), pass.json(), town.json()],
          },
        ],
        if (sent != null) 'token': '01234567-abcd-efab-cdef-012345678901',
      };
    });
    final key = await _open(t, LoopCollections(library: library));
    for (final i in [0, 1]) {
      await t.tap(find.byType(Checkbox).at(i));
      await t.pumpAndSettle();
    }
    await capture(t, key, 'atelier-mobile-collections');
    await _tap(t, 'Aperçu du partage');
    await capture(t, key, 'atelier-mobile-partage');
    await t.tap(find.byTooltip('Retirer de l’aperçu').first);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Retirer de l’aperçu'));
    await t.pumpAndSettle();
    expect(find.textContaining('Aucun lieu à partager'), findsOneWidget);
    await t.tap(find.byTooltip('Fermer'));
    await t.pumpAndSettle();
    expect(sent, isNull);
    await _tap(t, 'Aperçu du partage');
    expect(find.byTooltip('Retirer de l’aperçu'), findsNWidgets(2));
    await t.tap(find.byTooltip('Retirer de l’aperçu').first);
    await t.pumpAndSettle();
    await _tap(t, 'Créer le lien');
    expect(sent, {
      'action': 'share',
      'id': 5,
      'revision': 1,
      'selection': [1],
    });
    expect(
      collectionLink('https://club.example/api', '0123456789abcdef')?.path,
      '/collection',
    );
    expect(collectionLink('https://club.example', '###/path'), isNull);
  });

  testWidgets(
    'Les créneaux conservent le départ et les pauses de la seule étape choisie',
    (t) async {
      final library = _library(
        (_, [body]) async => throw StateError('Aucune simulation demandée'),
      );
      await _open(
        t,
        ListenableProvider<OfflineLibrary?>.value(
          value: library,
          child: Scaffold(
            body: WeatherSlotButton(
              plan: {
                'start': stamp ~/ 1000,
                'lines': [loop(.2), loop(.1)],
                'stops': [
                  {'stage': 0, 'name': 'Bourg', 'seconds': 0, 'at': 0},
                  {'stage': 0, 'name': 'Lac', 'seconds': 3600, 'at': 12400},
                  {'stage': 1, 'name': 'Lac', 'seconds': 3600, 'at': 0},
                  {
                    'stage': 1,
                    'name': 'Belvédère',
                    'seconds': 4800,
                    'at': 5000,
                    'pause': 5,
                  },
                  {'stage': 1, 'name': 'Col', 'seconds': 7500, 'at': 11200},
                ],
              },
            ),
          ),
        ),
      );
      await _tap(t, 'Comparer les créneaux');
      expect(find.textContaining('Lac → Col'), findsOneWidget);
      await t.tap(find.byTooltip('Fermer'));
      await t.pumpAndSettle();
      expect(find.byType(SlotComparison), findsNothing);
      await _tap(t, 'Comparer les créneaux');
      await _tap(t, 'Étape 2');
      final slots = t.widget<SlotComparison>(find.byType(SlotComparison));
      expect(slots.departure, day.add(const Duration(hours: 1)));
      final route = slots.routes.single;
      expect(route.name, 'Étape 2');
      expect(route.pause, 5);
      expect(route.seconds, 3600);
      expect(route.stops.single, {'meters': 5000, 'pause': 5});
    },
  );

  testWidgets('Créneaux hors ordre et mesures manquantes', (t) async {
    final delayed = Completer<Json>();
    final library = _library((path, [payload]) async {
      final dep = (payload as Json)['departures'].single;
      if (dep == stamp) return delayed.future;
      return {
        'checked': stamp - 900000,
        'slots': [
          {
            'route': 0,
            'departure': dep,
            'arrival': dep + 7200000,
            'samples': [
              {
                'at': dep,
                'meters': 0,
                'point': start.point,
                'rain': 0,
                'wind': 12,
                'gust': 36,
                'exposed': true,
              },
              {
                'at': dep + 3600000,
                'meters': 43000,
                'point': pass.point,
                'rain': 1.2,
                'wind': -6,
                'gust': 19,
              },
              {'at': dep + 7200000, 'meters': 86000, 'point': town.point},
            ],
          },
        ],
      };
    });
    final key = await _open(
      t,
      SlotComparison(
        library: library,
        routes: [SlotRoute('Boucle A', loop(.2), 6900, 30)],
        departure: day,
      ),
    );
    await t.tap(find.text('Simuler cet horaire'));
    await t.pump();
    await t.tap(find.text('16:00'));
    await t.pumpAndSettle();
    await _tap(t, 'Simuler cet horaire');
    delayed.complete({'slots': [], 'checked': 0});
    await t.pumpAndSettle();
    expect(find.textContaining('Vent de face'), findsOneWidget);
    await capture(t, key, 'atelier-mobile-meteo');
    await t.drag(find.byType(ListView), const Offset(0, -400));
    await t.pumpAndSettle();
    expect(find.text('Non couvert'), findsOneWidget);
  });

  testWidgets('Retour personnel, rendez-vous et perte de couverture', (
    t,
  ) async {
    final route = GuideRoute.read({
      'points': [
        [6.1, 45.1, 0],
        [6.25, 45.11, 12000],
        [6.4, 45.2, 28000],
        [6.28, 45.3, 44000],
        [6.15, 45.17, 62000],
      ],
      'schedule': [
        {
          'name': 'Retrouvailles au col',
          'kind': 'meeting',
          'meters': 48000,
          'pause': 20,
        },
      ],
    });
    final session = GuideSession(route)
      ..returnDeadline = stamp + 90 * 60000
      ..returnMargin = 15;
    session.accept(GuideFix(route.path.first, stamp, 4, 0, 0), stamp);
    int applied = 0;
    final key = await _open(
      t,
      Scaffold(
        appBar: AppBar(title: const Text('Guidage')),
        body: ListView(
          children: [
            ReturnReview(
              session: session,
              changed: () {},
              applied: () => applied++,
              clock: () => stamp,
              online: (req) async {
                return GuideRoute.read({
                  'points': [
                    [...req.start.coordinates, 0],
                    [...req.end.coordinates, req.start.distance(req.end)],
                  ],
                }, connector: true);
              },
            ),
          ],
        ),
      ),
    );
    await _tap(t, 'Revoir le retour');
    expect(find.text('Aucune liaison calculable'), findsNWidgets(2));
    expect(session.current, same(route));
    await _tap(t, 'Rechercher en ligne');
    expect(find.textContaining('Rendez-vous obligatoire'), findsOneWidget);
    await capture(t, key, 'atelier-mobile-retour');
    await _tap(t, 'Retour direct');
    expect(find.textContaining('Conflit avec le groupe'), findsOneWidget);
    expect(find.text('Suivre ce retour'), findsNothing);
    await _tap(t, 'Boucle courte');
    await _tap(t, 'Suivre ce retour');
    expect(applied, 1);
    expect(session.original, same(route));
    expect(session.local, isTrue);
  });
}
