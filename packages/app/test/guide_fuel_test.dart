import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_fuel.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';

// Same stage and personal reading as test/fuel_assistant.test.cjs.
const _now = 1767100000000;
const _scope = 'step:12';
const _reading = {'key': _scope, 'time': _now, 'limit': 49000};
const _bike = {'tank': 19, 'reserve': 20};
const _prefs = <String, dynamic>{
  'consumption': 5,
  'bike': _bike,
  'reading': _reading,
};

GuideRoute _route(List<List<num>> points) =>
    GuideRoute.read({'points': points});

void main() {
  test('matches FuelAssistant.scope for stages and unsigned GPX keys', () {
    final route = _route([
      [5, 45, 0],
      [5, 45.09, 10000],
      [5, 45.18, 20000],
    ]);
    expect(GuideFuel.scope(route, 12), _scope);
    expect(GuideFuel.scope(route, null), 'track:4063452453');
    expect(GuideFuel.scope(route, 0), 'track:4063452453');
    expect(GuideFuel.read(_prefs, 'step:13', _now), isNull);
    expect(GuideFuel.read(_prefs, GuideFuel.scope(route, null), _now), isNull);
  });

  test(
    'matches JS rounding at negative half units and ignores point distances',
    () {
      // Reference outputs from assets/ride_map/fuel_assistant.js scope().
      String key(double longitude, int distance) => GuideFuel.scope(
        _route([
          [6.123456, 45.000005, 0],
          [longitude, 42.876543, distance],
          [-2.630005, 44, 500000],
        ]),
        null,
      );
      expect(key(-.000005, 150000), 'track:1937226310');
      expect(key(-.000005, 180000), 'track:1937226310');
      expect(key(-.000006, 150000), 'track:483142293');
    },
  );

  test(
    'matches FuelAssistant.range with no group and preserves the reserve',
    () {
      final fuel = GuideFuel.read(
        {
          ..._prefs,
          'group': {'sharing': true, 'others': 2, 'reach': 19200},
        },
        _scope,
        _now,
      )!;
      expect(fuel.remaining(10000), 39000);
      expect(fuel.usable(10000), 19000);
      expect(fuel.remaining(30000), 19000);
      expect(fuel.usable(30000), 0);
      expect(fuel.remaining(50000), 0);
      expect(fuel.usable(50000), 0);
      expect(fuel.usable(double.nan), 0);
    },
  );

  test('caps a fill at whole kilometres before subtracting reserve', () {
    final fuel = GuideFuel.read(
      {
        'bike': {'tank': 17.3, 'reserve': 35},
        'consumption': 6.4,
        'reading': {..._reading, 'limit': 299000},
      },
      _scope,
      _now,
    )!;
    // FuelAssistant.range at progress 0, 50 km and 250 km.
    expect(fuel.remaining(0), 270000);
    expect(fuel.usable(0), 235000);
    expect(fuel.remaining(50000), 249000);
    expect(fuel.usable(50000), 214000);
    expect(fuel.usable(250000), 14000);
  });

  test('expiry and clock skew have the same inclusive limits as JS', () {
    final fuel = GuideFuel.read(_prefs, _scope, _now)!;
    for (final offset in [-3001, -3000, 86400000, 86400001]) {
      final valid = offset == -3000 || offset == 86400000;
      expect(fuel.valid(_now + offset), valid);
      expect(GuideFuel.read(_prefs, _scope, _now + offset) != null, valid);
    }
  });

  test('missing or malformed personal preferences cannot create range', () {
    for (final invalid in <Map<String, dynamic>>[
      {'bike': null},
      {'reading': 'invalid'},
      {
        'reading': {'key': _scope, 'limit': 49000},
      },
      {
        'reading': {..._reading, 'time': double.nan},
      },
      {
        'reading': {..._reading, 'limit': double.infinity},
      },
      {
        'bike': {..._bike, 'tank': '19'},
      },
      {
        'bike': {..._bike, 'reserve': -1},
      },
      {
        'bike': {..._bike, 'reserve': 380},
      },
      {'consumption': 0},
      {'consumption': double.nan},
      {'consumption': double.minPositive},
    ]) {
      expect(GuideFuel.read({..._prefs, ...invalid}, _scope, _now), isNull);
    }
  });
}
