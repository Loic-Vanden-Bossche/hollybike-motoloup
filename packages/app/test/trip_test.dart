import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/trip/day_editor.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/event/trip/trip_page.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_caller_participation_step_journey.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const titles = [
  'Chambéry – Briançon',
  'Route des Grandes Alpes',
  'Retour par le Vercors',
];

EventDetails details() {
  final d = EventDetails.empty();
  return d.copyWith(
    event: d.event.copyWith(
      id: 19,
      name: 'La grande traversée des Alpes',
      startDate: DateTime(2027, 6, 18, 8),
      endDate: DateTime(2027, 6, 20, 20),
      budget: 60000,
    ),
    callerParticipation: EventCallerParticipation(
      userId: 4,
      isImagesPublic: false,
      role: EventRole.organizer,
      joinedDateTime: DateTime(2026),
      journey: null,
      hasRecordedPositions: false,
    ),
    journeySteps: [
      for (final i in [0, 1, 2])
        EventJourneyStep(
          id: 81 + i,
          journeyId: 21 + i,
          name: ['Col du Galibier', 'Col de la Bonette', 'Col de Rousset'][i],
          position: i,
          isCurrent: i == 0,
          journey: MinimalJourney(
            id: 21 + i,
            file: null,
            start: null,
            end: null,
            destination: null,
            totalDistance: [174000, 235000, 193500][i],
            minElevation: null,
            maxElevation: null,
            totalElevationGain: 1000,
            totalElevationLoss: 500,
          ),
        ),
    ],
    expenses: [
      EventExpense(
        id: 1,
        name: 'Repas',
        date: DateTime(2027, 6, 19, 12),
        amount: 10509,
      ),
    ],
    totalExpense: 10509,
  );
}

TripDay day(int i) => TripDay(
  date: '2027-06-${18 + i}',
  title: titles[i],
  start: DateTime(2027, 6, 18 + i, 9),
  finish: DateTime(2027, 6, 18 + i, 18),
  steps: [81 + i],
  budget: [21002, 25000, 11023][i],
  bookings: [
    Booking(
      'food',
      'La Table du Col',
      at: DateTime(2027, 6, 18 + i, 12, 30),
      confirmed: true,
    ),
    if (i < 2)
      Booking(
        'stay',
        'Auberge des Mélèzes',
        note: 'Garage fermé derrière le chalet.',
        at: DateTime(2027, 6, 18 + i, 17, 30),
        confirmed: i == 0,
      ),
  ],
  rooms: i == 2
      ? []
      : const [
          Room('Chambre 12', ['a', 'b']),
        ],
);
TripPlan sample() => TripPlan(
  revision: 2,
  self: 4,
  manager: true,
  members: const {'a': 'Léa', 'b': 'Jules'},
  days: [day(0), day(1), day(2)],
);
void main() {
  loadVisualFonts();
  test('Jours calendaires, changements d’heure et bilan en centimes', () {
    final d = details(), p = sample();
    expect(multiDay(d.event), true);
    expect(tripDayNumber(d.event, DateTime(2027, 6, 17)), isNull);
    expect(tripDayNumber(d.event, DateTime(2027, 6, 18)), 1);
    expect(tripDayNumber(d.event, DateTime(2027, 6, 20, 23)), 3);
    expect(tripDayNumber(d.event, DateTime(2027, 6, 21)), isNull);
    expect(
      dayCount(
        d.event.copyWith(
          startDate: DateTime(2027, 3, 27, 22),
          endDate: DateTime(2027, 3, 29, 1),
        ),
      ),
      3,
    );
    expect(multiDay(d.event.copyWith(endDate: null)), false);
    expect(p.budget, 57025);
    expect(p.nights, 2);
    expect(TripTotals(p, d).meters, 602500);
    expect(TripTotals(p, d, day: day(1)).spent, 10509);
    expect(TripTotals(p, d, day: day(2)).spent, 0);
    final second = day(1).forDay(d);
    expect(second.event.startDate, DateTime(2027, 6, 19, 9));
    expect(second.journeySteps.single.id, 82);
    expect(second.currentJourney!.id, 22);
    expect(day(1).validate(d.event, p, null), isNotNull);
    expect(day(1).validate(d.event, p, day(1).date), isNull);
    for (final invalid in [
      {
        'steps': [81],
      },
      {'bookings': []},
      {
        'rooms': [
          {
            'name': 'A',
            'guests': ['a'],
          },
          {
            'name': 'B',
            'guests': ['a'],
          },
        ],
      },
      {'finish': DateTime(2027, 6, 19, 11).millisecondsSinceEpoch},
    ]) {
      final edited = TripDay.fromJson({...day(1).toJson(), ...invalid});
      expect(edited.validate(d.event, p, day(1).date), isNotNull);
    }
  });

  test('Étape du groupe, étapes terminées et changement de journée', () {
    final d = details().copyWith(currentStepId: 82);
    final full = TripDay.fromJson({
      ...day(1).toJson(),
      'steps': [83, 82, 81],
    });
    expect(full.nextStep(d)?.id, 82);
    expect(day(2).nextStep(d)?.id, 83);
    final recorded = d.copyWith(
      callerParticipation: d.callerParticipation!.copyWith(
        stepJourneys: [
          EventCallerParticipationStepJourney(
            stepId: 82,
            hasRecordedPositions: true,
            journey: UserJourney.fromJson({
              'id': 42,
              'file': 'trace.gpx',
              'created_at': '2027-06-19T13:00:00Z',
            }),
          ),
        ],
      ),
    );
    expect(full.nextStep(recorded)?.id, 83);
    expect(day(1).nextStep(recorded), isNull);
  });

  testWidgets(
    'Jour centré, suivi à minuit et choix conservé après actualisation et reprise',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      var now = DateTime(2027, 6, 18, 23, 59, 55);
      final d = details();
      final library = OfflineLibrary(
        directory: () async => Directory.systemTemp,
        live: () async => false,
        api: (path, [data]) async => sample().snapshot(null),
      );
      addTearDown(library.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: HollyTheme.dark,
            debugShowCheckedModeBanner: false,
            home: TripPage(
              details: d.copyWith(
                event: d.event.copyWith(startDate: DateTime(2027, 5, 1)),
              ),
              library: library,
              clock: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      void visible(int index) {
        expect(find.text(titles[index]).hitTestable(), findsOneWidget);
        final card = find.byKey(ValueKey(day(index).date));
        for (final text in [
          if (tripDate(now) == day(index).date) 'Prochaine étape',
          'Rendez-vous · 09:00 · Lieu à préciser',
          'Télécharger la journée',
        ]) {
          expect(
            find.descendant(of: card, matching: find.text(text)).hitTestable(),
            findsOneWidget,
          );
        }
      }

      visible(0);
      now = DateTime(2027, 6, 19);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      visible(1);
      await capture(tester, key, 'trip-today');
      final first = find.text(titles.first);
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      await tester.tap(first);
      await tester.pumpAndSettle();
      visible(0);
      await tester.tap(find.byTooltip('Actualiser le programme'));
      await tester.pumpAndSettle();
      visible(0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      now = DateTime(2027, 6, 20);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      visible(0);
      await tester.tap(find.byTooltip('Revenir à aujourd’hui'));
      await tester.pumpAndSettle();
      visible(2);
      await tester.tap(find.text(titles.last));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Actualiser le programme'));
      await tester.pumpAndSettle();
      expect(find.text('Prochaine étape'), findsNothing);
    },
  );

  testWidgets(
    'Création, réservation, répartition, suppression puis conservation des étapes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final data = sample().snapshot(null)..['days'] = <Map>[];
      final library = OfflineLibrary(
        directory: () async => Directory.systemTemp,
        live: () async => false,
        api: (path, [payload]) async {
          if (payload is Map) {
            final days = data['days'] as List;
            days.removeWhere((d) => d['date'] == payload['date']);
            if (payload['day'] != null) days.add(payload['day']);
            data['revision'] = (data['revision'] as int) + 1;
          }
          return data;
        },
      );
      addTearDown(library.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: HollyTheme.dark,
            debugShowCheckedModeBanner: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: TripPage(
              details: details(),
              library: library,
              clock: () => DateTime(2027, 6, 17),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final finder = find.text(label).first;
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap('Préparer la journée');
      await tester.enterText(find.byType(TextField).first, 'Col du Galibier');
      await tap('Col de la Bonette');
      await tap('Ajouter une réservation');
      await tap('Hébergement');
      final fields = find.descendant(
        of: find.byType(RideSheetForm),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, 'Hôtel des Cimes');
      await tap('Réservation confirmée');
      await capture(tester, key, 'ride-hebergement');
      await tap('Valider');
      await tap('Ajouter une chambre');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Attribuer'),
            )
            .onPressed,
        isNull,
      );
      await tap('Léa');
      await tap('Jules');
      await capture(tester, key, 'trip-room');
      expect(find.text('2 personnes sélectionnées'), findsOneWidget);
      await tap('Attribuer');
      await tap('Hôtel des Cimes');
      expect(find.text('Hébergement lié aux chambres.'), findsOneWidget);
      expect(find.text('Restaurant'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap('Enregistrer la journée');
      final saved = TripDay.fromJson((data['days'] as List).single);
      expect(saved.rooms.single.guests, ['a', 'b']);
      expect(saved.bookings.single.confirmed, isTrue);
      expect(saved.steps, [82]);
      await tap('Modifier la journée');
      await tap('Supprimer la journée');
      await tap('Supprimer');
      expect(data['days'], isEmpty);
      expect(
        find.text('3 étapes à répartir dans le programme.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Un numéro de chambre déjà pris reste corrigeable avant attribution',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 860);
      addTearDown(t.view.reset);
      final first = day(0).toJson();
      first['rooms'] = [
        const Room('Chambre 2', ['a']).toJson(),
      ];
      final plan = TripPlan(
        revision: 3,
        self: 4,
        manager: true,
        members: sample().members,
        days: [TripDay.fromJson(first), day(1), day(2)],
      );
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: HollyTheme.dark,
            debugShowCheckedModeBanner: false,
            home: DayEditor(
              details: details(),
              plan: plan,
              date: day(0).date,
              save: (_) => throw StateError('unexpected save'),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final target = find.text(label);
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await t.pumpAndSettle();
      expect(find.byType(Checkbox), findsOneWidget);
      expect(find.text('Affectée au samedi 19 juin'), findsOneWidget);
      await t.ensureVisible(find.text('Ajouter une chambre'));
      await t.pumpAndSettle();
      await capture(t, key, 'journee-reservations');
      await tap('Ajouter une chambre');
      expect(find.text('Chambre 3'), findsOneWidget);
      expect(find.text('Déjà attribué'), findsOneWidget);
      await tap('Jules');
      final field = find.descendant(
        of: find.byType(RideSheetForm),
        matching: find.byType(TextFormField),
      );
      await t.enterText(field, ' chambre 2 ');
      await t.pumpAndSettle();
      expect(find.text('Ce nom de chambre est déjà utilisé.'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Attribuer'),
            )
            .onPressed,
        isNull,
      );
      await t.enterText(field, 'Chambre 3');
      await t.pumpAndSettle();
      await tap('Attribuer');
      expect(find.text('Tout le groupe est logé.'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Une erreur renvoie au champ concerné en paysage, même avec le texte agrandi',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(640, 320);
      addTearDown(t.view.reset);
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: HollyTheme.light,
            debugShowCheckedModeBanner: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.8)),
              child: child!,
            ),
            home: DayEditor(
              details: details(),
              plan: sample(),
              date: day(0).date,
              save: (_) => throw StateError('unexpected save'),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, '');
      t.view.viewInsets = const FakeViewPadding(bottom: 136);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      final save = find.text('Enregistrer la journée');
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(
        find.text('Donnez un nom à la journée.').hitTestable(),
        findsOneWidget,
      );
      await capture(t, key, 'journee-erreur-paysage');
      await t.enterText(find.byType(TextField).first, 'Briançon');
      await t.pumpAndSettle();
      expect(find.text('Donnez un nom à la journée.'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  for (final (mode, width, scale) in [
    ('night', 390.0, 1.0),
    ('day', 390.0, 1.0),
    ('small', 320.0, 1.65),
  ]) {
    testWidgets('Voyage, horaires et édition · $mode', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 860);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final changes = <Map>[];
      final library = OfflineLibrary(
        directory: () async => Directory.systemTemp,
        live: () async => false,
        api: (path, [data]) async {
          expect(path, '/events/19/trip');
          final result = sample().snapshot(null);
          if (data is Map) {
            changes.add(data);
            final days = result['days'] as List;
            if (data['day'] == null) {
              days.removeAt(0);
            } else {
              days[0] = data['day'];
            }
          }
          return result;
        },
      );
      addTearDown(library.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: mode == 'day' ? HollyTheme.light : HollyTheme.dark,
            debugShowCheckedModeBanner: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: mode != 'day',
              ),
              child: child!,
            ),
            home: TripPage(
              details: details(),
              library: library,
              clock: () => DateTime(2027, 6, 17),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await capture(tester, key, 'trip-$mode');
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.scrollUntilVisible(
          target,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(titles.first);
      expect(find.text('Chambre 12 · Léa, Jules'), findsOneWidget);
      await tester.ensureVisible(find.text('Modifier la journée'));
      await tester.pumpAndSettle();
      await capture(tester, key, 'trip-day-$mode');
      await tap('Modifier la journée');
      await capture(tester, key, 'trip-editor-$mode');
      if (mode == 'small') {
        await tap('Chambre 12');
        final name = find.descendant(
          of: find.byType(RideSheetForm),
          matching: find.byType(TextFormField),
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await tester.enterText(name, 'Chambre du lac');
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(find.text('Attribuer')).dy, lessThan(540));
        await capture(tester, key, 'audit-chambre-clavier');
        tester.view.resetViewInsets();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Chambre 12'), findsOneWidget);
        await tap('Auberge des Mélèzes');
        await tester.ensureVisible(find.byTooltip('Retirer l’heure'));
        await tester.tap(find.byTooltip('Retirer l’heure'));
        await tester.pumpAndSettle();
        expect(find.text('Ajouter une heure'), findsOneWidget);
        await capture(tester, key, 'audit-hebergement-compact');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(TextField).first);
      }
      await tester.enterText(find.byType(TextField).first, 'Nouvelle étape');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Enregistrer les modifications ?'), findsOneWidget);
      await tester.tap(find.text('Continuer la saisie'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle étape'), findsOneWidget);
      expect(changes, isEmpty);
      await tester.tap(find.text('Enregistrer la journée'));
      await tester.pumpAndSettle();
      expect(changes.single['revision'], 2);
      expect(changes.single['day']['budget'], 21002);
      expect(changes.single['day']['title'], 'Nouvelle étape');
      expect(changes.single.containsKey('confirmRemoval'), isFalse);
      expect(find.text('Nouvelle étape'), findsOneWidget);
      await tap('Modifier la journée');
      await tap('Supprimer la journée');
      expect(
        find.textContaining('documents privés et partagés'),
        findsOneWidget,
      );
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(changes, hasLength(1));
      await tap('Supprimer la journée');
      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();
      expect(changes, hasLength(2));
      expect(changes.last['confirmRemoval'], isTrue);
      expect(changes.last['day'], isNull);
    });
  }
}
