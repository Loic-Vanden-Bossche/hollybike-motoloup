import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/weather/services/weather_forecast_api.dart';
import 'package:hollybike/weather/types/weather_trip.dart';
import 'package:hollybike/weather/widgets/weather_forecast_card.dart';
import 'package:hollybike/weather/widgets/weather_forecast_modal.dart';
import 'package:hollybike/weather/widgets/weather_hours.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

void main() {
  loadVisualFonts();
  final today = DateTime.now();
  DateTime slot(int hour, [int minute = 0]) =>
      DateTime(today.year, today.month, today.day + 1, hour, minute);
  int unix(int hour) => slot(hour).millisecondsSinceEpoch ~/ 1000;
  final point = {
    'latitude': 45.57,
    'longitude': 5.92,
    'city_name': 'Chambéry',
    'place_type': 'city',
  };
  final base = EventDetails.empty();

  EventDetails trip({int days = 1, bool file = true}) => base.copyWith(
    event: base.event.copyWith(
      startDate: slot(14, 30),
      endDate: slot((days - 1) * 24 + 19),
    ),
    currentJourney: MinimalJourney.fromJson({
      'id': 23,
      if (file) 'file': 'https://example.invalid/road',
      'start': point,
      'destination': {...point, 'latitude': 45.7, 'city_name': 'Aix-les-Bains'},
      'end': point,
    }),
  );

  late List<Uri> calls;
  late WeatherForecastApi api;
  bool fail = false;
  setUp(() {
    calls = [];
    fail = false;
    api = WeatherForecastApi(
      client: MockClient((request) async {
        calls.add(request.url);
        if (fail) return http.Response('', 503);
        final destination = request.url.queryParameters['latitude'] == '45.700';
        List<num> series(num Function(int) f) => [
          for (int i = 0; i <= 48; i++) f(i % 24),
        ];
        return http.Response(
          jsonEncode({
            'hourly': {
              'time': [for (int i = 0; i <= 48; i++) unix(i)],
              'temperature_2m': series(
                (i) => destination
                    ? 4
                    : i < 8
                    ? 2
                    : i <= 14
                    ? 8
                    : 7,
              ),
              'apparent_temperature': series((i) => i < 16 ? 5 : 3),
              'weather_code': series(
                (i) => destination
                    ? 0
                    : i < 15
                    ? 3
                    : i < 19
                    ? 61
                    : 1,
              ),
              'precipitation_probability': series(
                (i) => i < 16
                    ? 20
                    : i <= 19
                    ? 75
                    : 0,
              ),
              'precipitation': series((i) => i < 16 || i >= 20 ? 0 : 1.6),
              'wind_speed_10m': series((i) => 12),
              'wind_gusts_10m': series((i) => i == 17 ? 64 : 26),
              'is_day': series((i) => i >= 8 && i < 17 ? 1 : 0),
            },
            'daily': {
              'sunrise': [unix(8), unix(32)],
              'sunset': [unix(17), unix(41)],
            },
          }),
          200,
        );
      }),
    );
  });

  Future<GlobalKey> render(
    WidgetTester t, {
    bool light = false,
    bool large = false,
    int days = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(large ? 320 : 390, 844);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: light ? HollyTheme.light : HollyTheme.dark,
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(large ? 1.8 : 1),
              disableAnimations: large,
            ),
            child: child!,
          ),
          home: Scaffold(
            appBar: AppBar(title: const Text('La traversée des Bauges')),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: WeatherForecastCard(
                eventDetails: trip(days: days),
                api: api,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return key;
  }

  Future<void> tap(WidgetTester t, Finder control) async {
    await t.ensureVisible(control);
    await t.pumpAndSettle();
    await t.tap(control);
    await t.pumpAndSettle();
  }

  Finder inSheet(String text) => find.descendant(
    of: find.byType(WeatherForecastModal),
    matching: find.text(text),
  );

  Finder reading(String value) => find.descendant(
    of: find.byType(WeatherForecastModal),
    matching: find.byWidgetPredicate(
      (w) =>
          w is Text &&
          w.key == const ValueKey('weather-temperature') &&
          w.data == value,
    ),
  );

  testWidgets(
    'Départ, rafales à venir, changement de lieu et réutilisation du bulletin',
    (t) async {
      final key = await render(t);
      expect(find.text('Départ · Chambéry'), findsOneWidget);
      expect(find.text('8°C'), findsOneWidget);
      expect(find.text('20 %'), findsOneWidget);
      expect(find.text('Vérifier le parcours'), findsOneWidget);
      expect(find.text('Météo sur l’itinéraire'), findsOneWidget);
      expect(find.text('Radar des précipitations'), findsOneWidget);
      await capture(t, key, 'meteo-sortie');
      await tap(t, find.text('Prévisions heure par heure'));
      expect(calls, hasLength(1));
      expect(inSheet('Départ · 14:30'), findsOneWidget);
      expect(inSheet('Radar des précipitations'), findsOneWidget);
      expect(inSheet('16:00 · Fortes rafales'), findsOneWidget);
      expect(inSheet('Coucher 17:00'), findsOneWidget);
      await capture(t, key, 'meteo-heures');
      await tap(t, inSheet('16:00 · Fortes rafales'));
      expect(inSheet('64 km/h'), findsOneWidget);
      expect(inSheet('1,6 mm en 1 h'), findsOneWidget);
      expect(
        t.widget<WeatherHours>(find.byType(WeatherHours)).selected.rawTime,
        slot(16),
      );
      await capture(t, key, 'meteo-pluie');
      await tap(t, inSheet('Destination'));
      expect(calls, hasLength(2));
      expect(reading('4°C'), findsOneWidget);
      expect(
        t.widget<WeatherHours>(find.byType(WeatherHours)).selected.rawTime,
        slot(16),
      );
      await tap(t, inSheet('Départ'));
      expect(calls, hasLength(2));
      await tap(t, inSheet('Départ · 14:30'));
      expect(
        t.widget<WeatherHours>(find.byType(WeatherHours)).selected.rawTime,
        slot(14),
      );
      await tap(t, find.byTooltip('Fermer'));
      expect(find.byType(WeatherForecastModal), findsNothing);
      await tap(t, find.text('16:00 · Fortes rafales'));
      expect(
        t.widget<WeatherHours>(find.byType(WeatherHours)).selected.rawTime,
        slot(16),
      );
      expect(calls, hasLength(2));
    },
  );

  testWidgets('Voyage de deux jours, heure sélectionnée, thème clair', (
    t,
  ) async {
    final key = await render(t, light: true, days: 2);
    expect(find.text('Vérifier le parcours'), findsNothing);
    await tap(t, find.text('Prévisions heure par heure'));
    final chips = find.byType(ChoiceChip);
    expect(chips, findsNWidgets(4));
    await tap(t, chips.last);
    await tap(t, inSheet('15:00'));
    expect(
      t.widget<WeatherHours>(find.byType(WeatherHours)).selected.rawTime,
      slot(39),
    );
    expect(calls, hasLength(1));
    await capture(t, key, 'meteo-voyage');
    await t.drag(find.byType(WeatherHours), const Offset(-460, 0));
    await t.pumpAndSettle();
    await tap(t, inSheet('21:00'));
    expect(
      t.widget<WeatherHours>(find.byType(WeatherHours)).selected.isDay,
      isFalse,
    );
    await capture(t, key, 'meteo-nuit');
  });

  testWidgets(
    'Petit écran, gros caractères, premier échec puis panne pendant une actualisation',
    (t) async {
      fail = true;
      final key = await render(t, large: true);
      expect(find.byTooltip('Réessayer la météo'), findsOneWidget);
      expect(find.text('Météo sur l’itinéraire'), findsOneWidget);
      fail = false;
      await tap(t, find.byTooltip('Réessayer la météo'));
      await tap(t, find.text('Prévisions heure par heure'));
      await capture(t, key, 'meteo-etroit');
      fail = true;
      await tap(t, find.byTooltip('Actualiser la météo'));
      expect(find.textContaining('Échec de l’actualisation'), findsOneWidget);
      expect(reading('8°C'), findsOneWidget);
      fail = false;
      await tap(t, find.byTooltip('Réessayer la météo'));
      expect(find.textContaining('Échec de l’actualisation'), findsNothing);
      expect(calls, hasLength(4));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('La destination reste accessible si le départ est indisponible', (
    t,
  ) async {
    fail = true;
    await render(t);
    fail = false;
    await tap(t, find.text('Consulter un autre lieu'));
    expect(reading('4°C'), findsOneWidget);
    expect(calls, hasLength(2));
  });

  test(
    'Un nouveau bulletin suit l’heure courante dès que la sortie a commencé',
    () {
      final data = WeatherTrip(trip(), clock: slot(13));
      expect(data.referenceFor(slot(14)), slot(14, 30));
      expect(data.referenceFor(slot(15, 5)), slot(15, 5));
    },
  );

  test('Boucle sans fichier, lieu unique au retour et sortie annulée', () {
    final details = trip(file: false);
    final data = WeatherTrip(details);
    expect(data.places, hasLength(2));
    expect(data.route, isFalse);
    expect(data.visible, isTrue);
    expect(
      WeatherForecastCard.canShow(
        details.copyWith(
          event: details.event.copyWith(status: EventStatusState.canceled),
        ),
      ),
      isFalse,
    );
  });
}
