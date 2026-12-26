import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/widgets/route_weather_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

class _Forecast extends Fake implements RouteWeather {
  bool fail = false;
  int loads = 0;
  final hour = DateTime.utc(2026, 12, 26, 10).millisecondsSinceEpoch ~/ 1000;

  @override
  Future<Map<String, dynamic>> load(EventDetails details) async {
    loads++;
    if (fail) throw const FormatException('Tracé indisponible');
    return {
      'title': 'La traversée des Bauges',
      'timing': 'Roadbook · pauses comprises',
      'start': hour + 1800,
      'distance': 90900,
      'stops': [
        {
          'name': 'Chambéry',
          'seconds': 0,
          'meters': 0,
          'hours': {
            'time': [hour, hour + 3600],
            'temperature_2m': [7, 11],
            'weather_code': [3, 63],
            'precipitation_probability': [32, 70],
            'precipitation': [0, 1.2],
            'wind_speed_10m': [10, 20],
            'wind_gusts_10m': [23, 45],
          },
        },
        {
          'seconds': 1800,
          'meters': 28400,
          'pause': 20,
          'hours': {
            'time': [hour + 3600, hour + 7200],
            'temperature_2m': [3],
            'weather_code': [73],
            'precipitation_probability': [25, 120],
            'wind_speed_10m': [null],
            'wind_gusts_10m': [25, 61],
          },
        },
        {
          'name': 'Albertville',
          'seconds': 7200,
          'meters': 90900,
          'hours': {
            'time': [hour],
            'temperature_2m': [14],
          },
        },
      ],
    };
  }

  @override
  Stream<(int, String)> places(Map<String, dynamic> plan) async* {
    yield (1, 'Col des Prés');
  }
}

void main() {
  loadVisualFonts();
  final native = TargetPlatformVariant.only(TargetPlatform.linux);
  Future<GlobalKey> render(
    WidgetTester t,
    _Forecast forecast, {
    bool compact = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(compact ? 320 : 390, 860);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: compact ? HollyTheme.light : HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(compact ? 1.8 : 1),
              disableAnimations: compact,
            ),
            child: child!,
          ),
          home: RouteWeatherScreen(
            details: EventDetails.empty(),
            service: forecast,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return key;
  }

  testWidgets(
    'Sans WebView, les passages respectent les heures UTC et les mesures absentes',
    (t) async {
      final service = _Forecast();
      final key = await render(t, service);
      expect(find.text('9 °C'), findsOneWidget);
      expect(find.text('Pluie 70 % · 1,2 mm'), findsOneWidget);
      expect(find.text('Vent 15 km/h'), findsOneWidget);
      expect(find.text('Rafales 45 km/h'), findsOneWidget);
      expect(find.text('Col des Prés'), findsOneWidget);
      expect(find.textContaining('28,4 km · Pause 20 min'), findsOneWidget);
      expect(find.text('Rafales 61 km/h'), findsOneWidget);
      expect(find.text('Fortes rafales · Neige'), findsOneWidget);
      expect(find.textContaining('120 %'), findsNothing);
      expect(find.text('14 °C'), findsNothing);
      expect(find.text('Prévision indisponible'), findsOneWidget);
      expect(find.textContaining('Open-Meteo'), findsOneWidget);
      expect(service.loads, 1);
      await capture(t, key, 'meteo-passages');
    },
    variant: native,
  );

  testWidgets(
    'Le parcours se recharge après une panne même en gros caractères',
    (t) async {
      final service = _Forecast()..fail = true;
      final key = await render(t, service, compact: true);
      expect(find.text('Tracé indisponible'), findsOneWidget);
      await capture(t, key, 'meteo-parcours-erreur');
      service.fail = false;
      await t.tap(find.text('Réessayer'));
      await t.pumpAndSettle();
      expect(find.text('Chambéry'), findsOneWidget);
      await capture(t, key, 'meteo-passages-etroit');
      await t.scrollUntilVisible(find.text('Albertville'), 210);
      await t.pumpAndSettle();
      expect(service.loads, 2);
      expect(t.takeException(), isNull);
    },
    variant: native,
  );
}
