import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/trip/grand/grand_trip.dart';
import 'package:hollybike/event/trip/day_editor.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

int t(int hour, [int minutes = 0]) =>
    DateTime.utc(2029, 6, 16, hour - 2, minutes).millisecondsSinceEpoch;
JsonMap slot(
  int id,
  String kind,
  String name,
  int hour,
  int end, {
  int day = 1,
  String? mine = 'confirmed',
}) => {
  'id': id,
  'kind': kind,
  'name': name,
  'day': day,
  'start': t(hour),
  'end': t(end),
  'activity': 'gravel',
  'offset': 120,
  'endOffset': kind == 'ferry' ? 60 : 120,
  'capacity': 8,
  'offered': 0,
  'confirmed': 7,
  'waiting': 0,
  'mine': mine,
  'meters': kind == 'ride' ? 56000 : 0,
  'pause': 0,
  'destination': '',
};
List<JsonMap> stages() => [
  for (int i = 1; i <= 2; i++)
    <String, dynamic>{
      'day': i,
      'step': 15,
      'start': (i - 1) * 56000,
      'end': i * 56000,
      'meters': 56000,
      'ascent': i * 440,
      'minutes': i == 1 ? 248 : 299,
      'changes': i == 1 ? ['Auberge du lac'] : [],
      'overTime': false,
      'overRange': false,
      'line': i == 1
          ? [
              [6.23, 45.10],
              [6.26, 45.08],
              [6.3, 45.09],
              [6.32, 45.12],
              [6.34, 45.13],
              [6.32, 45.14],
              [6.28, 45.13],
              [6.29, 45.16],
              [6.33, 45.19],
              [6.32, 45.2],
              [6.35, 45.21],
              [6.37, 45.20],
            ]
          : [
              [6.37, 45.20],
              [6.39, 45.22],
              [6.39, 45.26],
              [6.40, 45.28],
              [6.42, 45.28],
              [6.45, 45.30],
              [6.44, 45.31],
              [6.45, 45.33],
              [6.45, 45.34],
              [6.42, 45.34],
            ],
    },
];

JsonMap view() => {
  'manager': true,
  'self': 2,
  'revision': 15,
  'phase': 'Scheduled',
  'activity': 'gravel',
  'from': t(8),
  'to': t(44),
  'days': [
    {
      'id': 1,
      'date': '2029-06-16',
      'title': 'Le tour du lac',
      'offset': 120,
      'endOffset': 120,
      'start': t(8),
      'finish': t(23),
      'members': 8,
      'totals': {'ride': 56000, 'ferry': 8500},
      'bookings': [
        {'kind': 'stay', 'name': 'Auberge du lac'},
      ],
    },
    {
      'id': 2,
      'date': '2029-06-17',
      'title': 'Les alpages',
      'offset': 120,
      'endOffset': 120,
      'start': t(32),
      'finish': t(44),
      'members': 6,
    },
  ],
  'steps': [
    {'name': 'Traversée des lacs', 'activity': 'gravel', 'id': 15},
  ],
  'services': [
    {
      ...slot(1, 'ride', 'Col des Prés', 8, 12, mine: null),
      'step': 15,
      'confirmed': 6,
    },
    slot(2, 'meal', 'Pique-nique au port', 12, 13),
    {
      ...slot(3, 'ferry', 'Bac du lac', 14, 16),
      'destination': 'Marina',
      'meters': 8500,
    },
    {
      ...slot(4, 'meal', 'Dîner au gîte', 19, 21),
      'confirmed': 8,
      'capacity': 10,
    },
    {...slot(5, 'stay', 'Auberge du lac', 21, 33), 'confirmed': 8},
    slot(6, 'ride', 'Retour par la cascade', 34, 36, day: 2),
    slot(7, 'meal', 'Déjeuner du dimanche', 36, 37, day: 2, mine: null),
  ],
  'participation': {
    'from': 2,
    'to': 6,
    'services': [2, 3, 4, 5, 6],
  },
  'gear': [
    {
      'id': 12,
      'day': 1,
      'personal': false,
      'quantity': 2,
      'bag': 'Sacoche droite',
      'name': 'Kit de réparation',
      'grams': 320,
    },
    {
      'id': 13,
      'day': 1,
      'personal': false,
      'quantity': 1,
      'bag': '',
      'name': 'Tente',
      'grams': 2100,
      'carrier': 2,
      'carrierName': 'Noé',
    },
    {
      'id': 14,
      'day': 1,
      'personal': true,
      'quantity': 1,
      'bag': 'Guidon',
      'name': 'Chargeur',
      'carrier': 2,
    },
  ],
  'gaps': [
    {
      'day': 1,
      'activity': 'gravel',
      'kind': 'water',
      'total': 56000,
      'longest': 33000,
      'alternative': 23000,
      'limit': 25000,
      'missing': 2,
    },
  ],
  'supplies': [
    {
      'id': 1,
      'day': 1,
      'activity': 'gravel',
      'kind': 'water',
      'name': 'Fontaine',
      'meters': 23000,
      'checked': t(-48),
      'backup': false,
    },
    {
      'id': 2,
      'day': 1,
      'activity': 'gravel',
      'kind': 'water',
      'name': 'Village',
      'meters': 41000,
      'checked': null,
      'backup': true,
    },
  ],
  'lodgings': [
    {
      'id': 4,
      'day': 1,
      'name': 'Auberge du lac',
      'cycle': true,
      'motor': true,
      'power': null,
      'late': false,
    },
  ],
  'stages': stages(),
};

void main() {
  loadVisualFonts();
  late GlobalKey key;
  late List<JsonMap> requests, sent;
  setUp(() {
    key = GlobalKey();
    requests = [];
    sent = [];
  });
  Future<JsonMap> preview([JsonMap? change]) async {
    requests.add(change!);
    if (change['action'] == 'clock') {
      return {
        'plans': [
          for (final i in [0, 1])
            {
              'name': i == 0 ? 'Bac du lac' : 'Départ suivant',
              'start': t(7 + i, 45),
              'arrival': t(16 + i),
              'limit': t(14 + i),
              'offset': 120,
              'endOffset': 60,
              'margin': i == 0 ? -15 : 45,
              'affected': ['Pique-nique au port'],
              'steps': [
                {
                  'name': 'Col des Prés',
                  'start': t(7 + i, 45),
                  'offset': 120,
                  'minutes': 240,
                  'pause': 30,
                },
              ],
            },
        ],
      };
    }
    if (change['action'] == 'template') {
      return {
        'days': [
          for (final i in [1, 2])
            {
              'number': i,
              'steps': 1,
              'providers': ['Auberge du lac'],
              'checks': i == 1 ? 2 : 0,
              'services': [
                {
                  'kind': 'ride',
                  'activity': 'gravel',
                  'minutes': 480,
                  'duration': 240,
                },
              ],
            },
        ],
      };
    }
    return {'stages': stages()};
  }

  Future<bool> submit(JsonMap payload) async {
    sent.add(payload);
    return true;
  }

  Future<void> render(
    WidgetTester tester,
    Widget child, {
    double width = 390,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => RepaintBoundary(
          key: key,
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
        home: EventWorkspace(
          title: child is FamilyView ? 'Prévenir un proche' : 'Le grand voyage',
          body: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> page(WidgetTester tester, String tab, {JsonMap? data}) => render(
    tester,
    GrandTripView(
      data: data ?? view(),
      initial: tab,
      submit: submit,
      preview: preview,
      documents: (_, date) => sent.add({'documents': date}),
      payments: (_, date) => sent.add({'payments': date}),
      family: (_, day, slots) => sent.add({'family': day['id']}),
      navigate: (id) => sent.add({'step': id}),
    ),
  );
  Future<void> tap(WidgetTester tester, String label) async {
    final finder = find.text(label).first;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  test('a night after the last stop or crossing the scheduled departure is rejected', () {
    final services = rows(view(), 'services');
    expect(
      checkParticipation(services, 2, 4, {2, 5}),
      contains('après votre départ'),
    );
    expect(checkParticipation(services, 2, 6, {2, 3, 4, 5, 6}), isNull);
    services[4]['end'] = t(37);
    expect(
      checkParticipation(services, 2, 6, {5}),
      contains('après votre départ'),
    );
    expect(
      checkParticipation(services, 4, 6, {2}),
      contains('avant votre arrivée'),
    );
  });
  test(
    'private links use HTTPS and a fragment without login or account data',
    () {
      const token = '00000000-0000-0000-0000-000000000001';
      expect(
        familyLink('https://club.example/api', token).toString(),
        'https://club.example/proche#$token',
      );
      expect(familyLink('https://club.example/api', 'invalid/other'), isNull);
      expect(familyLink('https://id@club.example', token), isNull);
      expect(familyLink('http://club.example', token), isNull);
    },
  );
  test('weight totals include item quantity and flag absent weights', () {
    expect(gearWeight(rows(view(), 'gear')), '2,74 kg + 1 poids inconnu');
  });
  test('moving a day previews services shifted by departure, without mutating the day', () {
    final data = view();
    final names = shiftedBookings(
      data,
      '2029-06-16',
      TripDay(
        date: '2029-06-17',
        title: 'Séjour',
        start: DateTime.fromMillisecondsSinceEpoch(t(32)),
        finish: DateTime.fromMillisecondsSinceEpoch(t(43)),
      ),
    );
    expect(names.first, contains(clubDate(t(32))));
    expect(names.last, contains('Auberge du lac'));
    expect(rows(data, 'services').first['start'], t(8));
  });
  testWidgets(
    'a day separates train and riding distance and offers navigation for a linked step',
    (tester) async {
      await page(tester, 'Ma journée');
      expect(find.text('Roulé · 56 km'), findsOneWidget);
      expect(find.text('Bac · 8,5 km'), findsOneWidget);
      await capture(tester, key, 'grand-trip-day');
      await tap(tester, 'Voir l’étape sur la carte');
      expect(sent.single['step'], 15);
    },
  );
  testWidgets(
    'from the day, a cancelled review and a failed send preserve the new selection',
    (tester) async {
      await render(
        tester,
        GrandTripView(
          data: view(),
          preview: preview,
          submit: (v) async {
            sent.add(v);
            return sent.length > 1;
          },
        ),
      );
      await tap(tester, 'Modifier ma participation');
      final dinner = find.widgetWithText(CheckboxListTile, 'Dîner au gîte');
      await tester.ensureVisible(dinner);
      await tester.pumpAndSettle();
      await tester.tap(dinner);
      await tester.pumpAndSettle();
      await tap(tester, 'Vérifier ma participation');
      expect(
        find.textContaining('Places libérées · Dîner au gîte'),
        findsOneWidget,
      );
      await tester.tap(find.text('Annuler').last);
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(find.text('Vérifier ma participation'), findsOneWidget);
      await tap(tester, 'Vérifier ma participation');
      await tap(tester, 'Confirmer mes choix');
      expect(find.textContaining('Envoi non confirmé'), findsOneWidget);
      await tap(tester, 'Choisir mes étapes');
      await tap(tester, 'Vérifier ma participation');
      await tap(tester, 'Confirmer mes choix');
      expect(sent, hasLength(2));
      expect(sent.first['participation']['services'], [2, 3, 5, 6]);
      expect(sent.last, sent.first);
      expect(find.textContaining('Envoi non confirmé'), findsNothing);
    },
  );
  testWidgets(
    'a partial stay has its own bounds and one summary before sending',
    (tester) async {
      await page(tester, 'Ma participation');
      await capture(tester, key, 'grand-trip-participation');
      await tap(tester, 'Choisir mes étapes');
      await capture(tester, key, 'grand-trip-choice');
      await tap(tester, 'Vérifier ma participation');
      expect(sent, isEmpty);
      await tap(tester, 'Confirmer mes choix');
      expect(sent.single['participation'], {
        'from': 2,
        'to': 6,
        'services': [2, 3, 4, 5, 6],
      });
      expect(sent.single['revision'], 15);
    },
  );
  testWidgets('offer the first waiting person a single vacant service only', (
    tester,
  ) async {
    final data = view();
    rows(data, 'services').first.addAll({
      'waiting': 1,
      'members': [
        {'name': 'Lina', 'id': 9, 'state': 'waiting'},
      ],
    });
    await page(tester, 'Réservations', data: data);
    await capture(tester, key, 'grand-trip-service');
    await tap(tester, 'Proposer la place');
    expect(find.text('Lina'), findsOneWidget);
    await capture(tester, key, 'grand-trip-offer');
    await tap(tester, 'Envoyer la proposition');
    expect(sent.single['action'], 'offer');
    expect(sent.single['id'], 1);
  });
  testWidgets('a new connection collects local dates and offsets separately', (
    tester,
  ) async {
    await page(tester, 'Réservations');
    await tap(tester, 'Ajouter une liaison');
    await capture(tester, key, 'grand-trip-link');
    expect(find.text('Fuseau du départ'), findsOneWidget);
    expect(find.text('Fuseau de l’arrivée'), findsOneWidget);
    await tap(tester, 'UTC+02:00');
    await tester.enterText(find.byType(TextField).last, '+05:30');
    await tester.pumpAndSettle();
    await tap(tester, 'UTC+05:30');
    expect(find.textContaining('08:00 · UTC+05:30'), findsOneWidget);
    expect(find.textContaining('09:00 · UTC+02:00'), findsOneWidget);
    expect(sent, isEmpty);
  });
  testWidgets('a volunteer reviews their new load first', (tester) async {
    await page(tester, 'Matériel commun');
    await capture(tester, key, 'grand-trip-gear');
    await tap(tester, 'Je le prends');
    expect(sent, isEmpty);
    await tap(tester, 'Confirmer le portage');
    expect(sent.single['action'], 'take');
    expect(sent.single['id'], 12);
  });
  testWidgets(
    'one alternative reduces water gap and unknown needs remain visible',
    (tester) async {
      await page(tester, 'Autonomie');
      expect(find.text('33 km sans halte'), findsOneWidget);
      expect(find.text('Avec replis · 23 km au plus'), findsOneWidget);
      expect(find.text('2 déclarations manquantes'), findsOneWidget);
      await capture(tester, key, 'grand-trip-water');
      expect(sent, isEmpty);
    },
  );
  testWidgets(
    'simulation keeps time zone, last departure and margins without editing the ticket',
    (tester) async {
      await page(tester, 'Horaires');
      await tap(tester, 'Fixer une heure limite');
      await tap(tester, 'Calculer le départ');
      expect(requests.single['id'], 3);
      expect(find.text('15 min de retard au départ prévu'), findsOneWidget);
      expect(find.textContaining('UTC+01:00'), findsNWidgets(2));
      expect(sent, isEmpty);
      await capture(tester, key, 'grand-trip-clock');
    },
  );
  testWidgets('reuse requests a sanitized preview, then a new date only', (
    tester,
  ) async {
    await page(tester, 'Réutiliser', data: {...view(), 'phase': 'Finished'});
    await tap(tester, 'Créer un modèle de voyage');
    expect(requests.single['action'], 'template');
    await capture(tester, key, 'grand-trip-model');
    await tap(tester, 'Choisir les dates');
    expect(sent, isEmpty);
    await tap(tester, 'Créer le brouillon');
    expect(sent.single.keys.toSet(), {'action', 'revision', 'date'});
    expect(sent.single['action'], 'reuse');
  });
  testWidgets(
    'only selected step ID and settings go to the server from a group',
    (tester) async {
      await page(tester, 'Préparer les journées');
      await tap(tester, 'Répartir sur plusieurs jours');
      await tap(tester, 'Calculer les journées');
      await capture(tester, key, 'grand-trip-split');
      expect(requests.single['step'], 15);
      expect(requests.single['split']['points'], isEmpty);
      await tap(tester, 'Déplacer la halte');
      await tap(tester, 'Recalculer les journées');
      expect(requests.last['split']['stops'], [56000]);
      expect(sent, isEmpty);
      await tap(tester, 'Enregistrer le découpage');
      await tap(tester, 'Enregistrer');
      expect(sent.single['step'], 15);
      expect(sent.single['action'], 'applySplit');
      expect(sent.single['split']['count'], 2);
    },
  );
  testWidgets(
    'sharing with a relative omits coordinates unless explicitly selected',
    (tester) async {
      final data = view();
      await render(
        tester,
        FamilyView(
          day: rows(data, 'days').first,
          services: rows(data, 'services'),
          host: 'https://test.example',
          data: {
            'links': [
              {
                'id': 1,
                'day': 1,
                'title': 'Bac du lac',
                'eta': t(16),
                'updated': t(10),
                'expires': t(23),
                'offset': 120,
              },
            ],
          },
          submit: submit,
          now: () => DateTime.fromMillisecondsSinceEpoch(t(8)),
        ),
      );
      await capture(tester, key, 'grand-trip-family');
      await tap(tester, 'Préparer un lien');
      await tap(tester, 'Voir comme mon proche');
      expect(sent, isEmpty);
      await capture(tester, key, 'grand-trip-privacy');
      await tap(tester, 'Créer le lien privé');
      expect(sent.single.containsKey('lat'), isFalse);
      expect(sent.single.containsKey('lon'), isFalse);
      expect(sent.single['action'], 'create');
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final name in [
    'Ma journée',
    'Ma participation',
    'Réservations',
    'Matériel commun',
    'Autonomie',
    'Horaires',
    'Préparer les journées',
    'Réutiliser',
  ]) {
    testWidgets('large text and narrow screens • $name', (tester) async {
      await render(
        tester,
        GrandTripView(
          data: {...view(), if (name == 'Réutiliser') 'phase': 'Finished'},
          initial: name,
          submit: submit,
          preview: preview,
        ),
        width: 320,
        scale: 1.55,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
