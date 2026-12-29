import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/offline/device_trial.dart';

Position _fix(
  int ms, {
  double speed = 0,
  double accuracy = 4,
  double latitude = 45,
}) => Position(
  timestamp: DateTime.fromMillisecondsSinceEpoch(ms),
  latitude: latitude,
  longitude: 6,
  speed: speed,
  accuracy: accuracy,
  speedAccuracy: 3,
  altitude: 0,
  heading: 0,
  altitudeAccuracy: 0,
  headingAccuracy: 0,
);

void main() {
  test('Un essai couvre réellement la durée écran éteint', () {
    final gps = PhoneTrialGps(0);
    for (var ms = 0; ms <= 300000; ms += 2000) {
      gps.accept(_fix(ms), now: ms, dark: ms >= 15000);
    }
    expect(gps.moving, isFalse);
    expect(gps.covered(300000, 300000), isTrue);
    expect(gps.covered(320000, 320000), isFalse);
    expect(gps.lost(320000), isTrue);
  });

  test(
    'Les points anciens, répétés et imprécis ne prolongent pas la mesure',
    () {
      final gps = PhoneTrialGps(0);
      for (final ms in [0, 2000, 4000, 6000]) {
        gps.accept(_fix(ms), now: ms, dark: true);
      }
      final fixes = gps.fixes;
      gps.accept(_fix(6000), now: 8000, dark: true);
      gps.accept(_fix(4000), now: 8000, dark: true);
      gps.accept(_fix(8000), now: 15000, dark: true);
      gps.accept(_fix(20000), now: 15000, dark: true);
      gps.accept(_fix(16000, accuracy: 80), now: 16000, dark: true);
      expect(gps.fixes, fixes);
      expect(gps.lost(22000), isTrue);
    },
  );

  test(
    'Un nombre élevé de relevés concentrés sur une minute ne suffit pas',
    () {
      final gps = PhoneTrialGps(0);
      for (var ms = 0; ms <= 300000; ms += 1000) {
        gps.accept(_fix(ms), now: ms, dark: ms < 60000);
      }
      expect(gps.fixes, greaterThan(30));
      expect(gps.lost(300000), isFalse);
      expect(gps.covered(300000, 300000), isFalse);
    },
  );

  test('Une marche lente ou un déplacement sans vitesse invalide l’arrêt', () {
    final walk = PhoneTrialGps(0);
    walk.accept(_fix(0, speed: .5), now: 0, dark: false);
    expect(walk.moving, isTrue);
    final jump = PhoneTrialGps(0);
    jump.accept(_fix(0), now: 0, dark: true);
    jump.accept(_fix(2000, latitude: 45.0002), now: 2000, dark: true);
    expect(jump.moving, isTrue);
  });
}
