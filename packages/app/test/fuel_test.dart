import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/positions/background/background_location_facade.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('sample appends the arrival and rounds the search area, even on sparse routes', () {
    expect(FuelRepository.samples([]), isEmpty);
    expect(
      FuelRepository.samples([
        [5.8912, 45.702, 0],
        [6.2912, 45.702, 30000],
      ]),
      [
        [5.89, 45.70],
        [6.02, 45.70],
        [6.16, 45.70],
        [6.29, 45.70],
      ],
    );
    expect(
      FuelRepository.samples([
        [5.8912, 45.702, 0],
        [6.2912, 45.702, 800000],
      ]).length,
      64,
    );
  });
  test('tank and grade are kept separate for each profile', () async {
    SharedPreferences.setMockInitialValues({});
    final first = FuelPreferences('fuel.example.1');
    await first.save({'liters': 17.5, 'fuel': 'E10'});
    expect(await first.read(), {'liters': 17.5, 'fuel': 'E10'});
    expect(await FuelPreferences('fuel.example.2').read(), isEmpty);
  });
  test(
    'a range reading survives reopening and damaged settings can be replaced',
    () async {
      const key = 'fuel.local.4';
      SharedPreferences.setMockInitialValues({key: '{'});
      final first = FuelPreferences(key);
      expect(await first.read(), isEmpty);
      final settings = {
        'fuel': 'SP98',
        'consumption': 5.2,
        'bike': {'name': 'Tracer', 'reserve': 20, 'tank': 19},
        'reading': {'time': 123, 'key': 'step:2', 'limit': 49200},
      };
      expect(await first.save(settings), isTrue);
      expect(await FuelPreferences(key).read(), settings);
      expect(await FuelPreferences('fuel.local.5').read(), isEmpty);
    },
  );
  test('Android tracking bridge provides a local fix and rejects inaccurate updates', () async {
    final facade = BackgroundLocationFacade();
    addTearDown(facade.dispose);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Future<void> fix(double lon, double accuracy) async {
      await messenger.handlePlatformMessage(
        'com.hollybike/location_bridge',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('position', {
            'lat': 45.7,
            'lng': lon,
            'ts': '2026-12-17T10:00:00Z',
            'accuracy': accuracy,
          }),
        ),
        (_) {},
      );
    }

    await fix(5.9, 10);
    await fix(5.1, 500);
    expect(facade.lastFix?.lng, 5.9);
    expect(facade.lastFix?.time, DateTime.utc(2026, 12, 17, 10));
  });
}
