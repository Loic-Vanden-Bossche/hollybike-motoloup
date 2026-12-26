import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/widgets/journey/journey_import_review.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_menu.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/journey/utils/journey_import_trace.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

const _track = '''<?xml version="1.0"?>
<gpx xmlns="http://www.topografix.com/GPX/1/1" version="1.1" creator="Test">
  <wpt lon="10" lat="10" />
  <trk>
    <trkseg>
      <trkpt lat="0" lon="0"><ele>100</ele></trkpt>
      <trkpt lat="0" lon="0.01"/>
    </trkseg>
    <trkseg>
      <trkpt lat="0" lon="30" />
      <trkpt lat="0" lon="30.01" />
    </trkseg>
  </trk>
</gpx>''';

const _json = '''{"type":"FeatureCollection","features":[
{"type":"Feature","geometry":{"type":"Point","coordinates":[10,20]}},
{"type":"Feature","geometry":{"type":"MultiLineString","coordinates":[
[[0,0],[0.01,0,9]],[[30,0],[30.01,0]]
]}}]}''';

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'GPX et GeoJSON excluent les points isolés et les sauts entre segments',
    () {
      for (final (raw, gpx) in [(_track, true), (_json, false)]) {
        final result = JourneyImportTrace.parse(raw, gpx: gpx);
        expect(result.lines, hasLength(2));
        expect(result.lines.first.first, [0, 0]);
        expect(result.lines.last.last, [30.01, 0]);
        expect(result.meters, closeTo(2226, 1));
      }
    },
  );

  test('Un fichier GPX préfixé peut contenir uniquement un itinéraire', () {
    const route = '''<x:gpx xmlns:x="http://www.topografix.com/GPX/1/1">
      <x:rte><x:rtept lon="4" lat="45"/><x:rtept lon="4" lat="46"/></x:rte>
    </x:gpx>''';
    final trace = JourneyImportTrace.parse(route, gpx: true);
    expect(trace.meters, closeTo(111319, 1));
    expect(trace.lines.single.first, [4, 45]);
  });

  test('Aucun tracé vide, invalide ou partiel ne peut être confirmé', () {
    for (final input in [
      '<gpx><wpt lat="10" lon="10"/></gpx>',
      _track.replaceFirst('lat="0"', 'lat="95"'),
      _track.replaceFirst('lat="0"', 'lat="NaN"'),
      _track.replaceFirst('</gpx>', ''),
    ]) {
      expect(
        () => JourneyImportTrace.parse(input, gpx: true),
        throwsA(anything),
      );
    }
  });

  testWidgets('Un changement de fichier remplace le tracé avant tout envoi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final files = [null, File('vide.gpx'), File('club.geojson')];
    File? reviewed;
    await tester.pumpWidget(
      MaterialApp(
        theme: HollyTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                reviewed = await showRideSheet<File>(
                  context: context,
                  builder: (_) => JourneyImportReview(
                    initial: File('trace.gpx'),
                    eventName: 'Tour du lac',
                    pick: () async => files.removeAt(0),
                    load: (file) async => switch (file.path) {
                      'trace.gpx' => JourneyImportTrace.parse(
                        _track,
                        gpx: true,
                      ),
                      'vide.gpx' => JourneyImportTrace.parse(
                        '<gpx/>',
                        gpx: true,
                      ),
                      _ => JourneyImportTrace.parse(_json, gpx: false),
                    },
                  ),
                );
              },
              child: const Text('Aperçu'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, 'Aperçu');
    expect(find.text('Sortie · Tour du lac'), findsOneWidget);
    expect(find.text('2,2 km'), findsOneWidget);
    expect(find.textContaining('Départ · 0.00000°'), findsOneWidget);
    expect(find.textContaining('30.01000°'), findsOneWidget);
    expect(
      tester.widget<RoutePreview>(find.byType(RoutePreview)).cacheOnly,
      isTrue,
    );
    await _tap(tester, 'Changer de fichier');
    expect(find.text('trace.gpx'), findsOneWidget);
    await _tap(tester, 'Changer de fichier');
    expect(find.byType(RoutePreview), findsNothing);
    expect(find.textContaining('Aucun tracé utilisable'), findsOneWidget);
    await _tap(tester, 'Ajouter à la sortie');
    expect(reviewed, isNull);
    await _tap(tester, 'Changer de fichier');
    expect(find.text('club.geojson'), findsOneWidget);
    expect(find.byType(RoutePreview), findsOneWidget);
    expect(reviewed, isNull);
    await _tap(tester, 'Ajouter à la sortie');
    expect(reviewed?.path, 'club.geojson');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Une bibliothèque vide ne se propose jamais elle-même', (
    tester,
  ) async {
    NewJourneyType? source;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                source = await showUploadJourneyMenu(
                  context,
                  includeLibrary: false,
                );
              },
              child: const Text('Parcours'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, 'Parcours');
    await _tap(tester, 'Importer');
    await _tap(tester, 'Changer de source');
    await _tap(tester, 'Réutiliser');
    expect(source, NewJourneyType.userJourney);
  });
}
