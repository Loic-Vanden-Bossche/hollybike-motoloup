import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/studio/fixtures.dart';

void main() {
  test(
    'Le carnet, le trajet et le bilan utilisent les mêmes distances',
    () async {
      final garage = GarageData(), reports = Reports();
      final book = await garage.load();
      final journey = reports.journey;
      final report = (await reports.debrief(journey.id)).first;
      expect(book.distance(), rides.fold<int>(0, (n, r) => n + r.meters));
      expect(book.records.first.meters, journey.totalDistance);
      expect(report.distance, journey.totalDistance);
      expect(report.gain, journey.totalElevationGain);
      expect(report.moving! + report.stopped!, journey.totalTime);
      expect(report.sectors.reduce((a, b) => a + b), report.turns);
      expect(report.left! + report.right!, report.turns);
      expect(report.hairpins, lessThan(report.turns!));
      expect(guideRoute().cues.first.road, 'Route du col');
      for (final r in rides) {
        expect(r.path.length, r.at.length);
        expect(r.at.last.round(), r.meters);
        expect(r.path.map((p) => p.coordinates), r.outline['lines'][0]);
        for (var i = 1; i < r.at.length; i++) {
          expect(
            r.at[i] - r.at[i - 1],
            closeTo(r.path[i].distance(r.path[i - 1]), 5),
          );
        }
      }
    },
  );
  test('Les sources de production ne référencent pas le studio', () async {
    await for (final f in Directory('lib').list(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        expect(
          await f.readAsString(),
          isNot(contains('tool/studio/')),
          reason: f.path,
        );
      }
    }
  });
}
