import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/journey/navigation/guide_canvas.dart';
import 'package:hollybike/journey/navigation/guide_notification.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';
import 'navigation_test.dart' show fix, journey;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  test('a nearby start is not a turn, an off-route alert or a reroute', () {
    final session = journey();
    final notifications = GuideNotificationFrames();
    final voice = GuideAnnouncements();
    Map<String, Object?>? frame(int now) => notifications.next(
      session,
      const GuideScene(),
      now,
      voice: true,
      discreet: true,
    );

    for (final t in [0, 2000, 4000, 6000]) {
      session.accept(fix(23, 0, t, speed: 0, accuracy: 4), t);
      expect(session.approachingStart, isTrue);
      expect(session.deviated, isFalse);
      expect(session.request(t), isNull);
      expect(voice.repeat(session, t), isNull);
      final notice = frame(t);
      if (t == 0) {
        expect(notice!['title'], 'Rejoindre le départ');
        expect(notice['detail'], '23 m à vol d’oiseau');
        expect(notice['chip'], '23 m');
        expect(notice['direction'], 'gps');
        expect(notice.containsKey('progress'), isFalse);
        expect(notice['urgent'], isFalse);
      } else {
        expect(notice, isNull);
      }
    }

    session.accept(fix(3, 0, 8000, accuracy: 4), 8000);
    final joined = frame(8000)!;
    expect(joined['direction'], 'right');
    expect(joined['title'], contains('Tournez à droite'));
    expect(voice.repeat(session, 8000), contains('Tournez à droite'));
    expect(joined['progress'], 0);
  });

  Future<void> render(
    WidgetTester tester,
    GlobalKey key,
    GuideSession session,
    int now, {
    ThemeData? theme,
  }) async {
    final clubRide = theme != null;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? HollyTheme.light,
        themeAnimationDuration: Duration.zero,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          key: key,
          child: GuidePanel(
            title: clubRide ? 'Sortie du club' : 'Balade personnelle',
            session: session,
            now: now,
            day: theme?.brightness != Brightness.dark,
            online: true,
            voice: false,
            preparing: false,
            recalculate: false,
            onVoice: () {},
            onSun: () {},
            onRecalculate: () {},
            onDetails: () {},
            retry: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('club guidance keeps controls and readings distinct', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final session = journey()..accept(fix(23, 0, 0, speed: 0, accuracy: 4), 0);
    for (final name in clubPresets.keys) {
      for (final mode in Brightness.values) {
        final theme = HollyTheme.forClub(mode, presetClub(name));
        final panel = theme.colorScheme.primaryContainer;
        await render(tester, key, session, 0, theme: theme);
        final variant = '$name-${mode.name}';
        final button = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Voix'),
        );
        final border = button.style!.side!.resolve({})!;
        expect(
          contrast(border.color, panel),
          greaterThanOrEqualTo(3),
          reason: variant,
        );
        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        final track = Color.alphaBlend(bar.backgroundColor!, panel);
        expect(
          contrast(bar.color!, track),
          greaterThanOrEqualTo(3),
          reason: variant,
        );
        for (final label in ['km/h', 'Météo +', '± 4 m', 'TRACÉ LOCAL']) {
          final text = tester.widget<Text>(find.text(label));
          expect(
            contrast(text.style!.color!, panel),
            greaterThanOrEqualTo(4.5),
            reason: '$variant · $label',
          );
        }
        await capture(tester, key, 'guide-departure-$variant');
      }
    }
  });

  testWidgets('departure, lost GPS and confirmed route have distinct signs', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final session = journey();
    const club = Association(
      id: 5,
      name: 'Les virées',
      status: 'Enabled',
      day: {'accent': '#8d4558', 'action': '#99563f'},
    );
    final theme = HollyTheme.forClub(Brightness.light, club);
    final colors = theme.colorScheme;
    GuideCanvas canvas() =>
        tester.widget<GuideCanvas>(find.byType(GuideCanvas));

    session.accept(fix(23, 0, 0, speed: 0, accuracy: 4), 0);
    await render(tester, key, session, 0);
    expect(find.text('23 m'), findsOneWidget);
    expect(find.text('Rejoindre le départ'), findsOneWidget);
    expect(find.text('Distance à vol d’oiseau'), findsOneWidget);
    expect(find.text('PRÉCISION GPS'), findsOneWidget);
    expect(find.text('± 4 m'), findsOneWidget);
    expect(find.text('PARCOURS'), findsOneWidget);
    expect(find.text('Tournez à droite'), findsNothing);
    expect(find.text('D 912'), findsNothing);
    await capture(tester, key, 'guide-departure');

    await render(tester, key, session, 11000);
    expect(find.text('Rejoindre le départ'), findsNothing);
    expect(find.text('Consignes en attente'), findsOneWidget);
    session.accept(fix(3, 0, 12000, speed: 0, accuracy: 4), 12000);
    await render(tester, key, session, 12000);
    expect(find.text('Rejoindre le départ'), findsNothing);
    expect(find.text('Tournez à droite'), findsOneWidget);
    expect(find.text('PRÉCISION GPS'), findsNothing);
    expect(find.text('RESTANT'), findsOneWidget);
    await capture(tester, key, 'guide-joined');
    expect(canvas().clubColors, isNull);
    await render(tester, key, session, 12000, theme: theme);
    expect(canvas().clubColors?.secondary, const Color(0xff8d4558));
    expect(canvas().clubColors?.isClub, isTrue);
    expect(
      tester.widget<Text>(find.text('km/h')).style?.color,
      colors.secondary,
    );
    expect(find.text('Tournez à droite'), findsOneWidget);

    session.accept(fix(3, 10, 13000, accuracy: 34), 13000);
    await render(tester, key, session, 13000, theme: theme);
    expect(canvas().clubColors?.secondary, colors.secondary);
    expect(find.text('GPS ± 34 m'), findsOneWidget);
    await render(tester, key, session, 24000, theme: theme);
    expect(canvas().clubColors?.secondary, colors.secondary);
    expect(find.text('GPS ± 34 m'), findsNothing);
    expect(tester.widget<Text>(find.text('GPS')).style?.color, colors.onCopper);
  });
}
