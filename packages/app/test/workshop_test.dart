import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/workshop/workshop_page.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/solo/club_copy_screen.dart';
import 'package:hollybike/solo/field_journal.dart';
import 'package:hollybike/solo/field_note.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const trace = [
  [6.012, 45.034],
  [6.017, 45.038],
  [6.025, 45.042],
  [6.031, 45.041],
  [6.036, 45.039],
  [6.047, 45.044],
  [6.052, 45.042],
  [6.058, 45.036],
  [6.055, 45.032],
  [6.049, 45.028],
  [6.04, 45.026],
  [6.031, 45.027],
  [6.024, 45.03],
  [6.02, 45.029],
];
final alternate = [
  ...trace.take(3),
  [6.031, 45.048],
  [6.037, 45.049],
  [6.044, 45.047],
  ...trace.skip(5),
];
final start = DateTime(2035, 5, 12, 9).millisecondsSinceEpoch;
final route = <String, dynamic>{
  'journey': 1,
  'name': 'Boucle des alpages',
  'meters': 22750,
  'minutes': 78,
  'pauses': [15],
  'stops': [
    {'name': 'Fontaine', 'point': trace[4], 'pause': 15},
  ],
  'lines': [trace],
};
final variant = <String, dynamic>{
  ...route,
  'name': 'Par le col des Prés',
  'lines': [alternate],
  'meters': 24300,
  'minutes': 86,
  'pauses': [10],
};
JsonMap outing({bool finished = false}) => {
  'event': 5,
  'manager': true,
  'start': start,
  'phase': finished ? 'Finished' : 'Scheduled',
  'members': [
    {'id': 2, 'name': 'Anaïs'},
  ],
  'steps': [
    {
      'id': 9,
      'name': 'Tour des alpages',
      'activity': 'gravel',
      'base': 'abc',
      'version': 2,
      'assignee': 2,
      'reviewers': [2],
      'reviewerName': 'Anaïs',
      'affected': 12,
      'groups': ['Découverte', 'Grimpeurs'],
      'current': route,
      'proposals': [
        for (final i in [3, 4])
          {
            'id': i,
            'base': 'abc',
            'author': i == 3 ? 'Camille' : 'Lucie',
            'at': start - 86400000,
            'state': 'pending',
            'text': 'Éviter la passerelle fermée.',
            'route': variant,
          },
      ],
      'history': [
        {'version': 1, 'at': start - 90000000, 'route': variant},
      ],
    },
  ],
  'notes': [
    {
      'id': 2,
      'step': 9,
      'activity': 'gravel',
      'kind': 'works',
      'source': 'terrain',
      'author': 'Anaïs',
      'point': trace[2],
      'at': start - 86400000,
      'expires': 0,
      'text': 'Passerelle fermée près de la fontaine.',
    },
  ],
  if (finished)
    'report': {
      'covered': 1,
      'total': 1,
      'spent': 8450,
      'budget': 9000,
      'steps': [
        {
          'step': 9,
          'meters': 24150,
          'count': 4,
          'minutes': 86,
          'pause': 20,
          'start': start,
          'end': start + 106 * 60000,
          'lines': [alternate],
        },
      ],
    },
};

void main() {
  loadVisualFonts();
  test('pause comparison follows stop locations, not their order or names', () {
    JsonMap stops(List<int> indices) => {
      'pauses': [for (final _ in indices) 10],
      'stops': [
        for (final i in indices)
          {'name': 'Lieu $i', 'point': trace[i], 'pause': 10},
      ],
    };
    expect(
      routeDifference(stops([1, 2]), stops([2, 1])),
      isNot(contains('supprimée')),
    );
    expect(
      routeDifference(stops([1, 2]), stops([4, 2])),
      contains('1 pause supprimée (Lieu 1)'),
    );
    expect(
      routeDifference(stops([1, 1]), stops([1])),
      contains('1 pause supprimée (Lieu 1)'),
    );
    expect(
      routeDifference(
        {
          'pauses': [0, 10],
        },
        {
          'pauses': [0, 0],
        },
      ),
      contains('passage 2'),
    );
  });
  late GlobalKey key;
  late List<JsonMap> actions;
  setUp(() {
    key = GlobalKey();
    actions = [];
  });
  Future<void> render(WidgetTester t, Widget body) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: HollyTheme.dark,
        builder: (_, child) => RepaintBoundary(key: key, child: child),
        home: body,
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> page(
    WidgetTester t, {
    bool finished = false,
    JsonMap? fixture,
  }) => render(
    t,
    EventWorkspace(
      title: 'Atelier de parcours',
      body: WorkshopView(
        data: fixture ?? outing(finished: finished),
        step: 9,
        simulate: (body) async {
          actions.add(body);
          return {
            'groups': [
              {
                'name': 'Découverte',
                'speed': 18,
                'autonomy': 65,
                'offset': 0,
                'extraPause': 0,
                'legs': [
                  {
                    'step': 9,
                    'start': start,
                    'end': start + 5500000,
                    'pause': 15,
                    'warning': 'Arrivée après le rendez-vous.',
                  },
                ],
              },
            ],
          };
        },
        submit: (body) async {
          actions.add(body);
          return true;
        },
        library: (_) async => {
          'data': [
            {'id': 30, 'name': 'Sentier de la Crête', 'file': null},
            {'id': 31, 'name': 'Autour du lac', 'file': 'lake.gpx'},
          ],
        },
        bytes: (_) async => Uint8List(0),
      ),
    ),
  );
  Future<void> tap(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label).first);
    await t.pumpAndSettle();
    await t.tap(find.text(label).first);
    await t.pumpAndSettle();
  }

  testWidgets(
    'a reviewer may contribute but has no publishing or rehearsal controls',
    (t) async {
      final member = outing()..['manager'] = false;
      member['steps'].first['proposals'].last['state'] = 'approved';
      await page(t, fixture: member);
      expect(find.text('Aperçu'), findsNothing);
      expect(find.text('Proposer une variante'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -510));
      await t.pumpAndSettle();
      expect(find.text('Comparer les propositions'), findsOneWidget);
      expect(find.text('Publier cette version'), findsNothing);
      expect(find.text('Écarter cette proposition'), findsNothing);
      expect(actions, isEmpty);
    },
  );

  testWidgets('a stale proposal is kept for comparison only', (t) async {
    final stale = outing();
    stale['steps'].first['base'] = 'newer';
    await page(t, fixture: stale);
    await t.drag(find.byType(ListView).first, const Offset(0, -510));
    await t.pumpAndSettle();
    expect(find.textContaining('L’étape a changé'), findsOneWidget);
    expect(find.text('Approuver la variante'), findsNothing);
    expect(actions, isEmpty);
  });

  testWidgets(
    'a missing recording leaves the stage and budget visible without invented gaps',
    (t) async {
      final partial = outing(finished: true);
      partial['report']['covered'] = 0;
      partial['report']['steps'] = [
        {'step': 9, 'count': 0, 'lines': []},
      ];
      await page(t, fixture: partial);
      await tap(t, 'Prévu et réalisé');
      expect(find.textContaining('Aucun relevé'), findsOneWidget);
      expect(find.textContaining('Dépenses'), findsOneWidget);
      expect(find.text('+1400 m'), findsNothing);
      expect(find.byType(RoutePreview), findsNothing);
    },
  );

  testWidgets(
    'competing proposals share one comparison and require approval before publication',
    (t) async {
      await page(t);
      await capture(t, key, 'atelier-contributions');
      await tap(t, 'Proposition');
      expect(find.text('Tracé proposé'), findsOneWidget);
      expect(find.textContaining('Gravel · 24,3 km'), findsOneWidget);
      expect(
        t.widget<RoutePreview>(find.byType(RoutePreview)).lines.single,
        alternate,
      );
      await t.drag(find.byType(ListView).first, const Offset(0, -505));
      await t.pumpAndSettle();
      expect(find.textContaining('2 propositions'), findsOneWidget);
      expect(find.text('Publier cette version'), findsNothing);
      await t.ensureVisible(find.textContaining('2 propositions'));
      await t.pumpAndSettle();
      await capture(t, key, 'atelier-relecture');
      await tap(t, 'Approuver la variante');
      expect(actions.single, containsPair('base', 'abc'));
      expect(actions.single, containsPair('id', 4));
      await tap(t, 'Historique');
      expect(find.text('GPX · Version 2'), findsOneWidget);
    },
  );
  testWidgets('dated observation can be located without mutation', (t) async {
    await page(t);
    await tap(t, 'Observations');
    expect(find.text('À vérifier de nouveau'), findsOneWidget);
    t.view.physicalSize = const Size(390, 968);
    await t.pumpAndSettle();
    await capture(t, key, 'atelier-constat');
    await tap(t, 'Situer sur la carte');
    expect(find.text('45.04200, 6.02500'), findsOneWidget);
    expect(actions, isEmpty);
  });
  testWidgets('rehearsal edits only the simulation', (t) async {
    await page(t);
    await tap(t, 'Aperçu');
    await tap(t, 'Simuler la journée');
    expect(find.text('Arrivée après le rendez-vous.'), findsOneWidget);
    await capture(t, key, 'atelier-simulation');
    await tap(t, 'Adapter les horaires');
    await capture(t, key, 'atelier-horaires');
    await t.enterText(find.byType(TextFormField).at(1), '25');
    await tap(t, 'Recalculer');
    expect(actions.last['groups'].single['offset'], 25);
    expect(actions.last['groups'].single.containsKey('legs'), isFalse);
    expect(actions.map((a) => a['action']), ['simulate', 'simulate']);
  });
  testWidgets(
    'rehearsal keeps invalid edits visible above the keyboard and respects dismissal',
    (t) async {
      await page(t);
      await tap(t, 'Aperçu');
      await tap(t, 'Simuler la journée');
      await tap(t, 'Adapter les horaires');
      t.view.physicalSize = const Size(320, 640);
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.viewInsets = const FakeViewPadding(bottom: 230);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).at(1), '-1450');
      await tap(t, 'Recalculer');
      final message = find.text('De -1440 à 1440');
      expect(message, findsOneWidget);
      expect(
        t.getBottomLeft(message).dy,
        lessThan(t.getTopLeft(find.text('Recalculer')).dy),
      );
      await t.ensureVisible(find.byTooltip('Fermer'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Fermer'));
      await t.pumpAndSettle();
      expect(actions, hasLength(1));
    },
  );
  testWidgets(
    'a proposal requires a track and an explanation, and keeps the selected pauses',
    (t) async {
      await page(t);
      await tap(t, 'Proposer une variante');
      await tap(t, 'Sentier de la Crête');
      expect(find.text('Sans tracé'), findsOneWidget);
      await tap(t, 'Autour du lac');
      await tap(t, 'Proposer');
      expect(find.text('Ajoutez une explication.'), findsOneWidget);
      await t.enterText(
        find.byType(TextFormField).first,
        'Contourner les travaux.',
      );
      await t.enterText(find.byType(TextFormField).last, '0, 15, 0');
      await tap(t, 'Proposer');
      expect(actions.single, {
        'action': 'propose',
        'step': 9,
        'text': 'Contourner les travaux.',
        'base': 'abc',
        'journey': 31,
        'pauses': [0, 15, 0],
      });
    },
  );
  testWidgets('debrief compares anonymized readings against the itinerary', (
    t,
  ) async {
    await page(t, finished: true);
    await tap(t, 'Prévu et réalisé');
    await capture(t, key, 'atelier-bilan');
    expect(find.text('+1400 m'), findsOneWidget);
    expect(find.text('Préparer la prochaine édition'), findsOneWidget);
    expect(actions, isEmpty);
  });
  testWidgets('field notebook lets me review the selected position', (t) async {
    await render(
      t,
      FieldJournal(
        dir: Directory.systemTemp,
        trace: trace,
        breaks: const [],
        notes: const [],
        current: () => true,
      ),
    );
    await tap(t, 'Observation');
    await tap(t, 'Travaux');
    expect(find.text('Travaux'), findsOneWidget);
    await t.enterText(
      find.byType(TextField),
      'Passerelle fermée près de la fontaine.',
    );
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    await capture(t, key, 'atelier-terrain');
    expect(find.text('Ajouter une note de terrain'), findsOneWidget);
  });
  testWidgets(
    'notes start unchecked and masked points never become selectable',
    (t) async {
      await render(
        t,
        ClubCopyScreen(
          trace: trace,
          breaks: const [],
          dir: Directory.systemTemp,
          notes: [
            FieldNote('1', 'water', 'Chez moi', start, trace.first),
            FieldNote(
              '2',
              'works',
              'Passerelle fermée près de la fontaine.',
              start,
              trace[4],
            ),
          ],
        ),
      );
      await t.drag(find.byType(ListView).first, const Offset(0, -490));
      await t.pumpAndSettle();
      expect(find.text('Chez moi'), findsNothing);
      expect(t.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      await t.ensureVisible(find.byType(Checkbox));
      await t.tap(find.byType(Checkbox));
      await t.pumpAndSettle();
      expect(find.text('Notes à transmettre · 1'), findsOneWidget);
      await capture(t, key, 'atelier-transfert');
    },
  );
}
