import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/notification/ride_settings.dart';
import 'package:hollybike/notification/ride_settings_screen.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const _channel = MethodChannel('com.hollybike/ride_settings');
const _system = MethodChannel('com.hollybike/system');
const _audio = MethodChannel('com.hollybike/guidance');

class _Device {
  final values = <String, Object>{
    'mode': 'auto',
    'metrics': ['distance', 'duration', 'speed'],
    'trackingChip': 'distance',
    'navigationChip': 'turn',
    'promote': true,
    'trace': false,
    'elevation': false,
    'gps': true,
    'sync': true,
    'summary': true,
    'lockDetails': true,
    'supportsLive': true,
    'canPromote': true,
    'notifications': true,
    'guidance': 2,
    'tracking': 2,
    'recap': 2,
    'guiding': false,
  };
  final calls = <String>[];
  final system = <String?>[];
  final voice = <String>[];
  bool fail = false;
  Completer<void>? writing;
  final imageKey = GlobalKey();

  Future<void> start(
    WidgetTester t, {
    Size size = const Size(440, 3000),
    double scale = 1,
    bool light = false,
  }) async {
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'read':
          return values;
        case 'save':
          await writing?.future;
          if (fail) throw PlatformException(code: 'save');
          final patch = Map<String, Object>.from(call.arguments);
          expect(patch.length, 1);
          values.addAll(patch);
          return values;
        case 'summary':
          return values['summary'];
        case 'openPromotion':
          return false;
        default:
          throw MissingPluginException();
      }
    });
    messenger.setMockMethodCallHandler(_system, (call) async {
      expect(call.method, 'notificationSettings');
      system.add(call.arguments);
      return true;
    });
    messenger.setMockMethodCallHandler(_audio, (call) async {
      voice.add(call.method);
      return true;
    });
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(() {
      for (final channel in [_channel, _system, _audio]) {
        messenger.setMockMethodCallHandler(channel, null);
      }
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
    await t.pumpWidget(
      RepaintBoundary(
        key: imageKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: light ? HollyTheme.light : HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const SizedBox.shrink(),
          initialRoute: '/settings',
          routes: {'/settings': (_) => const RideSettingsScreen()},
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  loadVisualFonts();

  testWidgets(
    'Métriques bornées, ordre et préférences conservées entre modes',
    (t) async {
      final device = _Device();
      device.values['canPromote'] = false;
      device.values['supportsLive'] = false;
      await device.start(t);
      expect(device.calls, ['read']);
      expect(device.voice, isEmpty);
      expect(device.system, isEmpty);
      expect(find.text('Aperçu · Cockpit'), findsOneWidget);
      expect(find.text('Non pris en charge sur cet appareil'), findsOneWidget);
      expect(find.text('Demander la mise en avant'), findsNothing);
      Finder metric(String key) => find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(CheckboxListTile),
      );
      expect(t.widget<CheckboxListTile>(metric('altitude')).onChanged, isNull);
      await _tap(t, metric('speed'));
      await _tap(t, metric('altitude'));
      await _tap(t, find.byTooltip('Monter · Durée'));
      expect(device.values['metrics'], ['duration', 'distance', 'altitude']);
      expect(find.text('642 m'), findsOneWidget);
      await _tap(t, metric('duration'));
      await _tap(t, metric('distance'));
      expect(t.widget<CheckboxListTile>(metric('altitude')).onChanged, isNull);
      await _tap(t, find.text('Mini-tracé GPS'));
      await _tap(t, find.text('Profil altimétrique'));
      expect(find.byType(CustomPaint), findsWidgets);
      await _tap(t, find.text('Présentation'));
      await _tap(t, find.text('Minimaliste'));
      expect(find.text('Métriques du suivi GPS'), findsNothing);
      expect(find.text('Cockpit déplié'), findsNothing);
      expect(find.text('Live Updates'), findsNothing);
      await _tap(t, find.text('Présentation'));
      await _tap(t, find.text('Cockpit personnalisé'));
      expect(device.values['metrics'], ['altitude']);
      expect(device.values['trace'], isTrue);
      expect(device.values['elevation'], isTrue);
      expect(find.text('Tracé'), findsOneWidget);
      await _tap(t, find.text('Guidage'));
      expect(find.text('350 m · À droite'), findsOneWidget);
    },
  );

  testWidgets(
    'Réévalue la promotion et les canaux au retour des réglages Android',
    (t) async {
      final device = _Device();
      device.values['canPromote'] = false;
      await device.start(t);
      expect(find.text('Désactivé dans les réglages Android'), findsOneWidget);
      expect(find.text('Puce du suivi GPS'), findsNothing);
      await _tap(t, find.text('Réglages Android'));
      expect(device.calls, ['read', 'openPromotion']);
      expect(device.system, [null]);

      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      device.values['canPromote'] = true;
      device.values['guidance'] = 1;
      device.values['recap'] = 0;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(
        find.text('Disponible pour le suivi GPS uniquement'),
        findsOneWidget,
      );
      expect(find.text('Puce du guidage'), findsNothing);
      expect(find.text('Aperçu · Modèle Android'), findsOneWidget);
      await _tap(t, find.text('Bilan · Canal désactivé'));
      await _tap(t, find.textContaining('Importance trop faible'));
      expect(device.system, [null, 'rides_recap', 'ride_guidance']);
      await _tap(t, find.text('Puce du suivi GPS'));
      await _tap(t, find.text('Durée de sortie'));
      expect(device.values['trackingChip'], 'duration');
      expect(find.text('Puce possible · 30:00'), findsOneWidget);
      await _tap(t, find.text('Indications sur écran verrouillé'));
      expect(device.values['lockDetails'], isFalse);
      expect(find.text('Puce du suivi GPS'), findsNothing);
      expect(find.textContaining('Puce possible'), findsNothing);
      await _tap(t, find.text('Demander la mise en avant'));
      expect(find.text('Aperçu · Cockpit'), findsOneWidget);
      expect(device.values['trackingChip'], 'duration');
    },
  );

  testWidgets('Modèle Android, puce de guidage et autorisation générale', (
    t,
  ) async {
    final device = _Device();
    device.values.addAll({'mode': 'live', 'metricStyle': true});
    await device.start(t);
    expect(find.text('22,4 km'), findsOneWidget);
    expect(find.text('Cockpit déplié'), findsNothing);
    await _tap(t, find.text('Guidage'));
    expect(find.text('Puce possible · 350 m'), findsOneWidget);
    await _tap(t, find.text('Puce du guidage'));
    await _tap(t, find.text('Heure d’arrivée'));
    expect(device.values['navigationChip'], 'eta');
    expect(find.text('Puce possible · 350 m'), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    device.values['notifications'] = false;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.textContaining('Puce possible'), findsNothing);
    await _tap(t, find.text('Notifications désactivées sur ce téléphone'));
    expect(device.system, [null]);
  });

  testWidgets('Ne valide ni un double appui ni une écriture en échec', (
    t,
  ) async {
    final device = _Device();
    await device.start(t);
    expect(await RideSettings.summaryEnabled(), isTrue);
    device.writing = Completer<void>();
    final toggle = find.text('Bilan de fin de sortie');
    await t.tap(toggle);
    await t.pump();
    await t.tap(toggle, warnIfMissed: false);
    device.writing!.complete();
    await t.pumpAndSettle();
    expect(device.calls.where((name) => name == 'save'), hasLength(1));
    expect(await RideSettings.summaryEnabled(), isFalse);
    device.fail = true;
    await _tap(t, toggle);
    expect(find.text('Impossible d’enregistrer ce réglage.'), findsOneWidget);
    expect(await RideSettings.summaryEnabled(), isFalse);
    expect(
      t
          .widget<RideSwitch>(
            find.widgetWithText(RideSwitch, 'Bilan de fin de sortie'),
          )
          .value,
      isFalse,
    );
  });

  testWidgets(
    'Voix et intercom uniquement à la demande, sans perturber le guidage',
    (t) async {
      final device = _Device();
      await device.start(t);
      await _tap(t, find.text('Voix et intercom'));
      expect(device.voice, isEmpty);
      await _tap(t, find.text('Tester la voix'));
      expect(device.voice, ['prepare', 'speak']);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(device.voice.last, 'release');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      device.values['guiding'] = true;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('Test indisponible pendant le guidage'), findsOneWidget);
    },
  );

  testWidgets(
    'Sans canal local, ne divulgue pas de bilan et propose de réessayer',
    (t) async {
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        _channel,
        (call) async => throw MissingPluginException(),
      );
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
      expect(await RideSettings.summaryEnabled(), isFalse);
      await t.pumpWidget(const MaterialApp(home: RideSettingsScreen()));
      await t.pumpAndSettle();
      expect(find.textContaining('Réglages indisponibles'), findsOneWidget);
    },
  );

  testWidgets('Aperçu public sans tracé, métriques ni heure d’arrivée', (
    t,
  ) async {
    final device = _Device();
    device.values.addAll({'mode': 'cockpit', 'trace': true});
    await device.start(t);
    await _tap(t, find.text('Guidage'));
    expect(find.text('Parcours'), findsOneWidget);
    await _tap(t, find.byTooltip('Voir sur écran verrouillé'));
    expect(find.text('Parcours'), findsNothing);
    expect(find.text('350 m · À droite'), findsOneWidget);
    expect(find.text('GPS actif'), findsOneWidget);
    expect(find.textContaining('12,5'), findsNothing);
    await _tap(t, find.text('Réglages Android du guidage'));
    expect(device.system, ['ride_guidance']);
    await _tap(t, find.text('Indications sur écran verrouillé'));
    expect(find.text('350 m · À droite'), findsNothing);
    expect(find.text('GPS actif'), findsNothing);
    expect(find.text('Guidage moto'), findsOneWidget);
  });

  testWidgets(
    'reviewing the ordered metrics opens the unlocked tracking preview without saving',
    (t) async {
      final device = _Device();
      device.values.addAll({
        'mode': 'cockpit',
        'trace': true,
        'elevation': true,
      });
      await device.start(t, size: const Size(390, 844));
      await _tap(t, find.text('Présentation'));
      await capture(t, device.imageKey, 'presentation-choix');
      await _tap(t, find.text('Minimaliste'));
      await _tap(t, find.text('Présentation'));
      await _tap(t, find.text('Cockpit personnalisé'));
      await capture(t, device.imageKey, 'ride-presentation');
      await _tap(t, find.text('Guidage'));
      await _tap(t, find.byTooltip('Voir sur écran verrouillé'));
      final review = find.text('Revoir l’aperçu GPS');
      await Scrollable.ensureVisible(t.element(review), alignment: .85);
      await t.pumpAndSettle();
      await _tap(t, find.byTooltip('Monter · Durée'));
      await capture(t, device.imageKey, 'metriques-ordre');
      final written = device.calls.length;
      await _tap(t, review);
      expect(device.calls, hasLength(written));
      expect(find.text('Aperçu · Cockpit').hitTestable(), findsOneWidget);
      expect(find.text('30:00').hitTestable(), findsOneWidget);
      expect(
        t.getTopLeft(find.text('30:00')).dx,
        lessThan(t.getTopLeft(find.text('22,4 km')).dx),
      );
      await t.ensureVisible(find.text('Indications sur écran verrouillé'));
      await t.pumpAndSettle();
      await capture(t, device.imageKey, 'ride-verrouillage');
      expect(t.takeException(), isNull);
    },
  );

  for (final theme in ['light', 'dark', 'compact']) {
    testWidgets('Aperçu et réglages lisibles · $theme', (t) async {
      final device = _Device();
      device.values.addAll({
        'mode': 'cockpit',
        'trace': true,
        'elevation': true,
      });
      final compact = theme == 'compact';
      await device.start(
        t,
        size: compact ? const Size(320, 640) : const Size(400, 884),
        scale: compact ? 2 : 1,
        light: theme == 'light',
      );
      expect(t.takeException(), isNull);
      await capture(t, device.imageKey, 'ride-settings-$theme');
      await _tap(t, find.text('Présentation'));
      expect(t.takeException(), isNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Voix et intercom').hitTestable(),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(device.calls, ['read']);
    });
  }
}
