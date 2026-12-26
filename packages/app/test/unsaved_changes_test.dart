import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/rider/garage.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

void main() {
  loadVisualFonts();

  Future<void> open(
    WidgetTester t,
    SaveRide save, {
    bool compact = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = compact ? const Size(320, 560) : const Size(400, 800);
    addTearDown(t.view.reset);
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        theme: compact ? HollyTheme.dark : HollyTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: compact,
            textScaler: TextScaler.linear(compact ? 1.8 : 1),
          ),
          child: child!,
        ),
        home: const Scaffold(body: Text('Garage')),
      ),
    );
    key.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => BikeEditor(save: save)),
    );
    await t.pumpAndSettle();
  }

  final brand = find.byKey(const ValueKey('brand'));
  final model = find.byKey(const ValueKey('model'));

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  testWidgets('Fiche moto rétablie, retour direct sans écriture', (t) async {
    await open(t, (_) async => fail('Écriture inattendue'));
    await t.enterText(brand, 'Honda');
    await t.enterText(brand, '');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Garage'), findsOneWidget);
  });

  testWidgets('Fiche moto, flèche, reprise puis abandon en texte agrandi', (
    t,
  ) async {
    await open(t, (_) async => fail('Écriture inattendue'), compact: true);
    await t.enterText(brand, 'Honda');
    await tap(t, find.byType(BackButton));
    expect(find.text('Enregistrer les modifications ?'), findsOneWidget);
    await tap(t, find.text('Continuer la saisie'));
    expect(find.text('Honda'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, find.text('Abandonner'));
    expect(find.text('Garage'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Enregistrer valide, retient la saisie en erreur et bloque le retour pendant l’envoi',
    (t) async {
      final writes = <RiderJson>[];
      final result = Completer<bool>();
      await open(t, (change) async {
        writes.add(change);
        if (writes.length == 1) return false;
        return result.future;
      });
      Future<void> saveFromExit() async {
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await t.tap(find.text('Enregistrer').last);
        await t.pumpAndSettle();
      }

      await t.enterText(brand, 'Honda');
      await saveFromExit();
      expect(writes, isEmpty);
      expect(find.text('Champ requis'), findsOneWidget);
      await t.enterText(model, 'CB500F');
      await saveFromExit();
      expect(find.textContaining('Enregistrement impossible'), findsOneWidget);
      expect(find.text('CB500F'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Enregistrer').last);
      // Finish the exit sheet transition without waiting for the pending save.
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      expect(writes, hasLength(2));
      await t.binding.handlePopRoute();
      await t.pump();
      expect(find.byType(BikeEditor), findsOneWidget);
      expect(find.text('Abandonner'), findsNothing);
      result.complete(true);
      await t.pumpAndSettle();
      expect(writes, hasLength(2));
      expect(writes[1], writes[0]);
      expect(find.text('Garage'), findsOneWidget);
    },
  );
}
