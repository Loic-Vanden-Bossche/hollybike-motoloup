import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/shared/types/position.dart';
import 'package:hollybike/weather/bloc/weather_forecast_bloc.dart';
import 'package:hollybike/weather/bloc/weather_forecast_event.dart';
import 'package:hollybike/weather/bloc/weather_forecast_state.dart';
import 'package:hollybike/weather/services/weather_forecast_api.dart';
import 'package:hollybike/weather/types/weather_condition.dart';
import 'package:hollybike/weather/types/weather_forecast_response.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final today = DateTime(2026, 12, 31);
  DateTime slot(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 31, hour, minute);
  int stamp(int hour) => slot(hour).millisecondsSinceEpoch ~/ 1000;

  final readings = {
    'hourly': {
      'time': [
        for (final h in [9, 14, 15, 23, 24, 25]) stamp(h),
      ],
      'temperature_2m': [-3.1, 7.8, 8.6, 2, 1, 3],
      'weather_code': [0, 51, 53, 3, 0, 45],
      'apparent_temperature': [null, 4.2],
      'precipitation_probability': [0, 40, 65, 55, 33, 80],
      'precipitation': [0, 0, .7, .8, 1.4, 2],
      'wind_gusts_10m': [0, 20, 35],
      'wind_speed_10m': [0, 14.2, 9.1],
    },
    'daily': {
      'sunrise': [stamp(8)],
      'sunset': [stamp(17)],
    },
  };
  http.Response ok() => http.Response(jsonEncode(readings), 200);

  test(
    'Le créneau courant est conservé et les cumuls couvrent l’heure à venir',
    () {
      final report = decodeForecast(
        readings,
        first: today,
        until: slot(48),
        now: slot(14, 35),
      );
      final days = report.dailyWeather;
      expect(days.map((day) => day.date), ['2026-12-31', '2027-01-01']);
      expect(days.first.minTemperature, '-3°C');
      expect(days.first.maxTemperature, '9°C');
      expect(days.first.sunrise, slot(8));
      expect(days.first.sunset, slot(17));
      final hours = days.first.hourlyWeather;
      expect(hours.map((h) => h.time), ['14:00', '15:00', '23:00']);
      final current = hours.first;
      expect(current.rawTime, slot(14));
      expect(current.rawTime.isUtc, isFalse);
      expect(current.isDay, isTrue);
      expect(current.weatherCondition, WeatherCondition.drizzleLight);
      expect(current.code, 51);
      expect(current.temperature, '8°C');
      expect(current.feelsLike, 4.2);
      expect(current.rainPercent, 65);
      expect(current.rainMm, .7);
      expect(current.windKmh, 14.2);
      expect(current.gustKmh, 35);
      expect(hours[1].weatherCondition, WeatherCondition.drizzleModerate);
      expect(hours[1].rainPercent, isNull);
      expect(hours.last.rainMm, 1.4);
      expect(hours.last.isDay, isFalse);
      expect(days.last.hourlyWeather.first.rawTime, slot(24));
      expect(days.last.hourlyWeather.last.rainMm, isNull);
    },
  );

  test('Valeurs manquantes, séries désalignées et données de nuit', () {
    final report = decodeForecast(
      {
        'hourly': {
          'time': [
            stamp(7),
            stamp(8),
            null,
            stamp(9),
            stamp(10),
            stamp(11),
            stamp(12),
          ],
          'temperature_2m': [0, 1, 2, null, 3, 4],
          'weather_code': [0, 1, 0, 2, 999, 3],
          'is_day': [0, 1],
          'precipitation_probability': [0, 101, 42, -3],
          'precipitation': [0, -1, 5, 0],
          'wind_speed_10m': [double.nan, -2],
          'wind_gusts_10m': [null, '15'],
        },
      },
      first: today,
      until: slot(24),
      now: slot(7),
    );
    final readings = report.dailyWeather.single.hourlyWeather;
    expect(readings.map((h) => h.time), ['07:00', '08:00', '11:00']);
    expect(readings.first.isDay, isFalse);
    expect(readings.first.rainMm, isNull);
    expect(readings.first.rainPercent, isNull);
    expect(readings.first.windKmh, isNull);
    expect(readings.first.gustKmh, isNull);
    expect(readings[1].isDay, isTrue);
    expect(readings[1].rainMm, 0);
    expect(readings[1].rainPercent, isNull);
    expect(readings[1].windKmh, isNull);
    for (final data in [
      null,
      {},
      {
        'hourly': {
          'time': [stamp(4)],
        },
      },
      readings,
    ]) {
      expect(
        () =>
            decodeForecast(data, first: today, until: slot(24), now: slot(14)),
        throwsFormatException,
      );
    }
  });

  test(
    'Prévisions publiques en UTC, limitées aux journées locales demandées',
    () async {
      var count = 0;
      final client = MockClient((req) async {
        count++;
        expect(req.headers.containsKey('authorization'), isFalse);
        expect(req.url.host, 'api.open-meteo.com');
        final q = req.url.queryParameters;
        expect(q['latitude'], '45.575');
        expect(q['longitude'], '5.917');
        expect(q['timeformat'], 'unixtime');
        expect(q['timezone'], 'UTC');
        expect(
          q['start_date'],
          today.toUtc().toIso8601String().substring(0, 10),
        );
        expect(
          q['end_date'],
          slot(24).toUtc().toIso8601String().substring(0, 10),
        );
        return ok();
      });
      final api = WeatherForecastApi(client: client, now: () => slot(23, 55));
      final report = await api.fetchWeatherForecast(
        45.57487,
        5.91705,
        slot(23, 58).toUtc(),
        slot(23, 59).toUtc(),
      );
      expect(report.dailyWeather.single.hourlyWeather.single.rawTime, slot(23));
      expect(report.dailyWeather.single.hourlyWeather.single.rainPercent, 33);
      final far = DateTime(2027, 1, 15);
      await expectLater(
        api.fetchWeatherForecast(45, 5, far, far),
        throwsFormatException,
      );
      await expectLater(
        api.fetchWeatherForecast(double.nan, 5, today, today),
        throwsFormatException,
      );
      expect(count, 1);
    },
  );

  test(
    'Les lectures simultanées partagent les données puis le cache expire',
    () async {
      var now = slot(14, 48);
      var calls = 0;
      final api = WeatherForecastApi(
        client: MockClient((_) async {
          calls++;
          return ok();
        }),
        now: () => now,
      );
      Future<void> read({bool refresh = false}) async {
        final result = await api.fetchWeatherForecast(
          45,
          5,
          today,
          today,
          refresh: refresh,
        );
        expect(
          result.dailyWeather.single.hourlyWeather.first.rawTime.hour,
          now.hour,
        );
      }

      await Future.wait([read(), read(), read()]);
      await read();
      expect(calls, 1);
      now = slot(14, 58);
      await read();
      expect(calls, 2);
      now = slot(15);
      await read();
      expect(calls, 3);
      await Future.wait([read(refresh: true), read(refresh: true), read()]);
      expect(calls, 4);
    },
  );

  test('Un échec de mise à jour conserve le bulletin précédent sans bloquer la reprise', () async {
    var calls = 0;
    final refresh = Completer<http.Response>();
    final bloc = WeatherForecastBloc(
      startDate: slot(15),
      destination: const Position(
        latitude: 45,
        longitude: 5,
        altitude: null,
        placeName: null,
        placeType: 'unknown',
        cityName: null,
        countryName: null,
        countyName: null,
        stateName: null,
      ),
      weatherForecastApi: WeatherForecastApi(
        client: MockClient((_) async => ++calls == 2 ? refresh.future : ok()),
        now: () => slot(14, 50),
      ),
    );
    addTearDown(bloc.close);
    bloc.add(const FetchWeatherForecast());
    final first = await bloc.firstWhenNotLoading;
    expect(first, isA<WeatherForecastSuccess>());

    const event = FetchWeatherForecast(refresh: true);
    bloc
      ..add(event)
      ..add(event);
    final loading = await bloc.stream.first;
    expect(loading, isA<WeatherForecastLoading>());
    expect(loading.weatherForecast, same(first.weatherForecast));
    refresh.complete(http.Response('', 503));
    final failed = await bloc.firstWhenNotLoading;
    expect(failed, isA<WeatherForecastFailure>());
    expect(failed.weatherForecast, same(first.weatherForecast));
    bloc.add(event);
    expect(await bloc.firstWhenNotLoading, isA<WeatherForecastSuccess>());
    expect(calls, 3);
  });
}
