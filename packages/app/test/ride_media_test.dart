import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/shared/widgets/dialog/external_page.dart';
import 'package:hollybike/solo/field_journal.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_view/photo_view.dart';

Future<BuildContext> _screen(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: HollyTheme.dark,
      home: const Scaffold(body: Text('Carnet')),
    ),
  );
  return tester.element(find.text('Carnet'));
}

void main() {
  testWidgets('closing a voice note always stops playback', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(fieldAudio, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(fieldAudio, null));
    final context = await _screen(tester);
    for (final close in [
      find.text('Arrêter la lecture'),
      find.byTooltip('Fermer'),
    ]) {
      final result = reviewFieldMedia(context, 'audio', Uint8List(10));
      await tester.pumpAndSettle();
      expect(find.text('Mémo vocal'), findsOneWidget);
      await tester.tap(close);
      await tester.pumpAndSettle();
      await result;
    }
    expect(calls, ['play', 'clear', 'play', 'clear']);
  });

  testWidgets('a field photo opens in the zoomable viewer and closes', (
    tester,
  ) async {
    final bytes = (await rootBundle.load(
      'assets/images/placeholder_map_pin.png',
    )).buffer.asUint8List();
    final context = await _screen(tester);
    await tester.runAsync(() => precacheImage(MemoryImage(bytes), context));
    final result = reviewFieldMedia(context, 'photo', bytes);
    await tester.pumpAndSettle();
    expect(find.text('Photo de terrain'), findsOneWidget);
    expect(find.byType(PhotoView), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    await result;
    expect(find.byType(PhotoView), findsNothing);
  });

  testWidgets('unavailable browser offers explicit copy or cancel', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const browser = MethodChannel('plugins.flutter.io/url_launcher');
    messenger.setMockMethodCallHandler(browser, (call) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(browser, null));
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final url = Uri.parse('https://example.org/club/test');
    final context = await _screen(tester);
    for (final action in ['Annuler', 'Copier le lien']) {
      final result = openExternalPage(context, url);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsOneWidget);
      expect(copied, isNull);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      await result;
    }
    expect(copied, url.toString());
    expect(find.text('Lien copié'), findsOneWidget);
  });
}
