import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/departure_access.dart';
import 'package:hollybike/journey/navigation/directions.dart';
import 'package:hollybike/journey/navigation/guide_audio.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_preferences.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';
import 'navigation_test.dart' show fix, journey;

class _Access extends RideAccess {
  RideBlock? issue = RideBlock.gps;
  final opened = <RideBlock>[];
  final prompts = <RideBlock>[];
  bool? record;

  @override
  Future<RideBlock?> check({
    required bool notifications,
    RideBlock? ask,
  }) async {
    record = notifications;
    if (ask != null) {
      prompts.add(ask);
      issue = ask == RideBlock.location && notifications
          ? RideBlock.notification
          : null;
    }
    return issue;
  }

  @override
  Future<bool> open(RideBlock block) async {
    opened.add(block);
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  testWidgets(
    'Android · retour des réglages, demande suivante et reprise unique',
    (t) async {
      final access = _Access();
      final results = <bool>[];
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async => results.add(
                  await ensureRideAccess(
                    context,
                    recording: true,
                    access: access,
                  ),
                ),
                child: const Text('Rejoindre Chambéry'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }

      await tap('Rejoindre Chambéry');
      expect(access.prompts, isEmpty);
      await tap('Activer le GPS');
      expect(access.opened, [RideBlock.gps]);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      access.issue = RideBlock.location;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(access.prompts, isEmpty);
      await tap('Autoriser la localisation');
      expect(results, isEmpty);
      await tap('Autoriser les notifications');
      expect(access.prompts, [RideBlock.location, RideBlock.notification]);
      expect(results, [true]);
      expect(find.text('Rejoindre Chambéry'), findsOneWidget);
    },
  );

  testWidgets('Calcul seul · aucune notification, fermer annule la reprise', (
    t,
  ) async {
    final access = _Access()..issue = RideBlock.locationSettings;
    bool? result;
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await ensureRideAccess(context, access: access),
              child: const Text('Calculer'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Calculer'));
    await t.pumpAndSettle();
    expect(access.record, isFalse);
    await t.tap(find.text('Réglages de l’application'));
    expect(access.opened, [RideBlock.locationSettings]);
    await t.tap(find.byTooltip('Fermer'));
    await t.pumpAndSettle();
    access.issue = null;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('Intercom · voix facultative et conservation des préférences', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final options = const GuideOptions(background: false)
        .withSound(GuideSound.weather, false);
    await saveGuideOptions(options);
    const voice = MethodChannel('com.hollybike/guidance');
    final commands = <String>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(voice, (call) async {
      commands.add(call.method);
      return call.method == 'release' ? null : true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(voice, null));
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 740);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: HollyTheme.dark,
          home: const Scaffold(body: DepartureAudioCheck()),
        ),
      ),
    );
    await t.tap(find.text('Tester l’intercom'));
    await t.pumpAndSettle();
    expect(commands, isEmpty);
    await t.tap(find.text('Tester la voix'));
    await t.pumpAndSettle();
    expect(commands, ['prepare', 'speak']);
    expect(find.textContaining('Test envoyé'), findsOneWidget);
    await capture(t, key, 'intercom');
    await t.tap(find.byTooltip('Fermer'));
    await t.pumpAndSettle();
    expect(commands.last, 'release');
    expect((await readGuideOptions()).toJson(), options.toJson());
  });

  test(
    'Club · point GeoJSON borné, latitude en premier pour le guidage externe',
    () {
      for (final point in [
        [5, 96],
        [181, 45],
        [5],
        [0, double.nan],
        ['5', 44],
        null,
      ]) {
        expect(RideDestination.club({'name': 'Club', 'point': point}), isNull);
      }
      expect(
        RideDestination.club({
          'name': 'Club',
          'point': [5.9, 45.4],
        })!.coordinates,
        '45.4,5.9',
      );
    },
  );

  testWidgets('L’arrivée propose la sortie sans l’ouvrir automatiquement', (
    t,
  ) async {
    final session = journey();
    var opened = 0;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 730);
    addTearDown(t.view.reset);
    Future<void> render(int now) async {
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          home: GuidePanel(
            title: 'Rendez-vous',
            session: session,
            now: now,
            day: true,
            voice: false,
            preparing: false,
            recalculate: false,
            onVoice: () {},
            onSun: () {},
            onRecalculate: null,
            retry: () {},
            onArrival: () => opened++,
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    session.accept(fix(0, 60, 0), 0);
    await render(0);
    expect(find.text('Ouvrir la sortie'), findsNothing);
    session.accept(fix(898, 700, 78000, heading: 90, speed: 0), 78000);
    await render(78000);
    expect(session.arrived, isTrue);
    expect(opened, 0);
    await t.tap(find.text('Ouvrir la sortie'));
    expect(opened, 1);
  });
}
