import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/waitlist/registration.dart';
import 'package:hollybike/event/waitlist/waitlist.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

final now = DateTime(2027, 6, 12, 16).millisecondsSinceEpoch;
WaitData ticket({bool held = false}) => {
  'id': 52,
  'name': 'Camille Perrin',
  'position': held ? 0 : 2,
  'priority': false,
  if (held) 'deadline': now + 7200000,
};

WaitData fixture() => {
  'people': 16,
  'bikes': 12,
  'minutes': 120,
  'version': 3,
  'start': now + 86400000,
  'now': now,
  'registered': 15,
  'motorcycles': 12,
  'held': 0,
  'heldBikes': 0,
  'waiting': 1,
  'manager': false,
  'joined': false,
  'canOfferSeat': false,
  'seatOpen': false,
  'pilots': {'19': 'Anouk'},
  'queue': [],
};

class _List {
  final data = fixture();
  final changes = <WaitData>[];
  int? accepted, driver;
  Completer<WaitStatus>? slow;

  Future<WaitStatus> load([WaitData? change]) async {
    if (slow != null) {
      final current = slow!;
      slow = null;
      return current.future;
    }
    if (change != null) {
      changes.add(change);
      switch (change['action']) {
        case 'queue':
          data['mine'] = ticket();
        case 'withdraw':
          data.remove('mine');
        case 'seat':
          data['seatOpen'] = change['open'];
        case 'limits':
          data.addAll(change);
      }
    }
    return WaitStatus(data);
  }

  Future<bool> join({int? pilot, int? offer}) async {
    accepted = offer;
    driver = pilot;
    data.remove('mine');
    data['joined'] = true;
    return true;
  }
}

Future<GlobalKey> _mount(
  WidgetTester tester,
  _List source, {
  bool narrow = false,
  bool day = false,
  bool fromOffer = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(narrow ? 320 : 390, 860);
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: day ? HollyTheme.light : HollyTheme.dark,
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(
            disableAnimations: narrow,
            textScaler: TextScaler.linear(narrow ? 1.7 : 1),
          ),
          child: child!,
        ),
        home: Scaffold(
          appBar: AppBar(title: const Text('Traverse des Bauges')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RegistrationPanel(
                request: source.load,
                fromOffer: fromOffer,
                join: source.join,
                roster: (managed) =>
                    Text(managed ? 'Participants' : 'Rejoindre'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

Future<void> tap(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  test(
    'Les réservations bloquent les quotas, un passager ne consomme aucune moto',
    () {
      final data = fixture();
      expect(WaitStatus(data).full(null), true);
      expect(WaitStatus(data).full(19), false);
      data['held'] = 1;
      expect(WaitStatus(data).full(19), true);
      data['people'] = null;
      expect(WaitStatus(data).full(19), false);
      data['bikes'] = null;
      data['held'] = 0;
      expect(WaitStatus(data).enabled, false);
    },
  );

  testWidgets('Choisir une selle disponible permet de rejoindre sans moto', (
    tester,
  ) async {
    final source = _List();
    await _mount(tester, source, day: true);
    await tap(tester, '1 selle disponible');
    await tap(tester, 'Avec Anouk');
    await tap(tester, 'Rejoindre comme passager');
    expect(source.driver, 19);
    expect(source.changes, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Une selle disparue exige un nouveau choix, même sans autre pilote',
    (t) async {
      final source = _List();
      await _mount(t, source);
      await tap(t, '1 selle disponible');
      await tap(t, 'Avec Anouk');
      source.data['pilots'] = <String, String>{};
      await t.pump(const Duration(seconds: 31));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Cette selle n’est plus disponible'),
        findsOneWidget,
      );
      expect(find.text('Rejoindre la liste d’attente'), findsNothing);
      expect(find.text('Rejoindre comme passager'), findsNothing);
      await tap(t, 'Changer de place');
      await tap(t, 'Avec ma moto');
      expect(source.changes, isEmpty);
      await tap(t, 'Rejoindre la liste d’attente');
      expect(source.changes.single, {'action': 'queue'});
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'La saisie survit aux actualisations et les conflits sont explicites',
    (t) async {
      final source = _List();
      source.data.addAll({
        'manager': true,
        'joined': true,
        'queue': [ticket()],
      });
      await _mount(t, source);
      await tap(t, 'Gérer les inscriptions · 1 en attente');
      final fields = find.byType(TextField);
      Future<void> refresh() async {
        await t.tap(find.byTooltip('Actualiser la liste'));
        await t.pumpAndSettle();
      }

      const edits = ['18', '14', '75'];
      for (final (index, text) in edits.indexed) {
        await t.enterText(fields.at(index), text);
        await refresh();
        expect(t.widget<TextField>(fields.at(index)).controller!.text, text);
      }
      source.data.addAll({'people': 20, 'version': 4});
      await refresh();
      expect(find.textContaining('Enregistré : 20'), findsOneWidget);
      await tap(t, 'Enregistrer les limites');
      expect(source.changes, isEmpty);
      await tap(t, 'Garder ma saisie');
      await tap(t, 'Enregistrer les limites');
      expect(source.changes.single, {
        'action': 'limits',
        'version': 4,
        'people': 18,
        'bikes': 14,
        'minutes': 75,
      });
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final mode in ['dark', 'day', 'narrow']) {
    testWidgets('Liste, proposition automatique et confirmation · $mode', (
      tester,
    ) async {
      final source = _List();
      final key = await _mount(
        tester,
        source,
        narrow: mode == 'narrow',
        day: mode == 'day',
      );
      expect(find.text('Quota de motos atteint'), findsOneWidget);
      await capture(tester, key, 'signup-$mode');
      await tap(tester, 'Rejoindre la liste d’attente');
      expect(source.changes.single, {'action': 'queue'});
      expect(find.text('Liste d’attente · rang 2'), findsOneWidget);
      await capture(tester, key, 'waiting-$mode');
      source.data.addAll({
        'mine': ticket(held: true),
        'held': 1,
        'heldBikes': 1,
        'motorcycles': 11,
        'registered': 14,
      });
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Place à confirmer'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Confirmer ma place')).dy,
        lessThan(tester.getTopLeft(find.text('Participants')).dy),
      );
      await capture(tester, key, 'offer-$mode');
      await tap(tester, 'Confirmer ma place');
      expect(source.accepted, 52);
      expect(find.text('Confirmer ma place'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'Une actualisation lente ne rétablit pas une offre déjà acceptée',
    (tester) async {
      final source = _List();
      source.data['mine'] = ticket(held: true);
      await _mount(tester, source);
      final old = WaitStatus(source.data);
      final response = Completer<WaitStatus>();
      source.slow = response;
      await tester.pump(const Duration(seconds: 31));
      expect(source.slow, isNull);
      await tap(tester, 'Confirmer ma place');
      expect(source.accepted, 52);
      response.complete(old);
      await tester.pumpAndSettle();
      expect(find.text('Confirmer ma place'), findsNothing);
      expect(find.text('Inscriptions'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Une ancienne alerte explique le statut actuel, sans opération', (
    tester,
  ) async {
    final source = _List();
    await _mount(tester, source, fromOffer: true);
    expect(find.textContaining('La proposition a expiré'), findsOneWidget);
    expect(find.text('Confirmer ma place'), findsNothing);
    source.data['mine'] = ticket();
    await tester.tap(find.byTooltip('Actualiser les places'));
    await tester.pumpAndSettle();
    expect(find.text('Liste d’attente · rang 2'), findsOneWidget);
    source.data.remove('mine');
    source.data['joined'] = true;
    await tester.tap(find.byTooltip('Actualiser les places'));
    await tester.pumpAndSettle();
    expect(find.text('Inscription confirmée'), findsOneWidget);
    expect(source.accepted, isNull);
    expect(source.changes, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('L’échéance coupe les actions même si le réseau ne répond plus', (
    tester,
  ) async {
    final source = _List();
    source.data['mine'] = {...ticket(), 'deadline': now + 5000};
    await _mount(tester, source, fromOffer: true);
    expect(find.text('Confirmer ma place'), findsOneWidget);
    final pending = Completer<WaitStatus>();
    source.slow = pending;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Confirmer ma place'), findsNothing);
    expect(find.text('Décliner'), findsNothing);
    pending.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('La proposition a expiré'), findsOneWidget);
    expect(find.text('Confirmer ma place'), findsNothing);
    expect(source.accepted, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Une réponse tardive ne prolonge pas une offre expirée', (
    tester,
  ) async {
    final source = _List();
    source.data['mine'] = {...ticket(), 'deadline': now + 5000};
    await _mount(tester, source, fromOffer: true);
    final pending = Completer<WaitStatus>();
    source.slow = pending;
    await tester.tap(find.byTooltip('Actualiser les places'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    pending.complete(WaitStatus(source.data));
    await tester.pumpAndSettle();
    expect(find.text('La proposition a expiré'), findsOneWidget);
    expect(find.text('Confirmer ma place'), findsNothing);
    expect(find.text('Décliner'), findsNothing);
    source.data['now'] = now + 6000;
    source.data['mine'] = {...ticket(held: true), 'id': 59};
    await tester.tap(find.byTooltip('Actualiser les places'));
    await tester.pumpAndSettle();
    await tap(tester, 'Confirmer ma place');
    expect(source.accepted, 59);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Décliner une offre expirée ne retire pas la demande suivante', (
    tester,
  ) async {
    final source = _List();
    source.data['mine'] = {...ticket(), 'deadline': now + 5000};
    await _mount(tester, source, fromOffer: true);
    await tap(tester, 'Décliner');
    source.data['mine'] = {...ticket(), 'id': 59};
    source.data['now'] = now + 6000;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tap(tester, 'Décliner');
    expect(source.changes, isEmpty);
    expect(find.text('Liste d’attente · rang 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Une proposition expirée disparaît sans confirmation implicite', (
    tester,
  ) async {
    final source = _List();
    source.data['mine'] = ticket(held: true);
    await _mount(tester, source);
    source.data.remove('mine');
    source.data['now'] = now + 7300000;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.textContaining('La proposition a expiré'), findsOneWidget);
    expect(find.text('Confirmer ma place'), findsNothing);
    expect(source.accepted, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Décliner nécessite confirmation, puis libère uniquement sa proposition',
    (tester) async {
      final source = _List();
      source.data['mine'] = ticket(held: true);
      await _mount(tester, source);
      await tap(tester, 'Décliner');
      await tap(tester, 'Annuler');
      expect(source.changes, isEmpty);
      await tap(tester, 'Décliner');
      await tap(tester, 'Décliner');
      expect(source.changes.single, {'action': 'withdraw', 'request': 52});
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Organisateur, quotas et exceptions', (tester) async {
    final source = _List();
    source.data.addAll({
      'joined': true,
      'manager': true,
      'canOfferSeat': true,
      'held': 1,
      'queue': [
        {...ticket(), 'position': 1},
        {
          ...ticket(held: true),
          'id': 53,
          'name': 'Aurélie',
          'pilot': 'Alexandre',
        },
      ],
    });
    final key = await _mount(tester, source);
    await tap(tester, 'Proposer ma selle');
    expect(source.changes.single, {'action': 'seat', 'open': true});
    await tap(tester, 'Gérer les inscriptions · 1 en attente');
    expect(find.text('+ 1 réservation'), findsOneWidget);
    await capture(tester, key, 'capacity');
    await tester.enterText(find.byType(TextField).first, '18');
    await tester.enterText(find.byType(TextField).last, '3');
    await tap(tester, 'Enregistrer les limites');
    expect(source.changes.length, 1);
    expect(find.text('De 5 à 1 440 min'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '90');
    await tap(tester, 'Enregistrer les limites');
    expect(source.changes.last, {
      'action': 'limits',
      'version': 3,
      'people': 18,
      'bikes': 12,
      'minutes': 90,
    });
    await tester.pump(const Duration(seconds: 3));
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    expect(find.text('PLACES RÉSERVÉES'), findsOneWidget);
    expect(find.text('LISTE D’ATTENTE'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Aurélie')).dy,
      lessThan(tester.getCenter(find.text('LISTE D’ATTENTE')).dy),
    );
    expect(
      tester.getCenter(find.text('Rang 1')).dy,
      greaterThan(tester.getCenter(find.text('LISTE D’ATTENTE')).dy),
    );
    await capture(tester, key, 'capacity-queue');
    await tap(tester, 'Donner la priorité');
    expect(source.changes.last, {'action': 'first', 'request': 52});
    await tester.pump(const Duration(seconds: 3));
    await tap(tester, 'Prolonger');
    expect(source.changes.last, {'action': 'extend', 'request': 53});
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Quotas facultatifs et retrait sur un écran étroit', (
    tester,
  ) async {
    final source = _List();
    source.data.addAll({
      'joined': true,
      'manager': true,
      'queue': [
        {...ticket(), 'priority': true, 'pilot': 'Alexandre Dupont'},
      ],
    });
    final key = await _mount(tester, source, narrow: true, day: true);
    await tap(tester, 'Gérer les inscriptions · 1 en attente');
    await capture(tester, key, 'capacity-large-text');
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, '');
    await tester.enterText(fields.at(1), '');
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.pumpAndSettle();
    await tap(tester, 'Enregistrer les limites');
    expect(source.changes.single, {
      'action': 'limits',
      'version': 3,
      'people': null,
      'bikes': null,
      'minutes': 120,
    });
    tester.view.viewInsets = const FakeViewPadding();
    tester.view.padding = const FakeViewPadding(bottom: 44);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Prioritaire'), findsOneWidget);
    expect(find.text('Donner la priorité'), findsNothing);
    expect(tester.getBottomLeft(find.text('Retirer')).dy, lessThan(860 - 44));
    await tap(tester, 'Retirer');
    await tap(tester, 'Annuler');
    expect(source.changes.length, 1);
    await tap(tester, 'Retirer');
    await tap(tester, 'Retirer');
    expect(source.changes.last, {'action': 'remove', 'request': 52});
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
