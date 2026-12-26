import 'package:hollybike/journey/navigation/guide_conditions.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/weather/types/weather_focus.dart';
import 'package:hollybike/weather/widgets/radar_screen.dart';
import 'package:hollybike/weather/widgets/route_weather_screen.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'road_check.dart';

String passageKm(num meters) =>
    'km ${NumberFormat('0.#', 'fr_FR').format(meters / 1000)}';

String passageTime(int seconds) => DateFormat(
  "HH 'h' mm · d MMM",
  'fr_FR',
).format(DateTime.fromMillisecondsSinceEpoch(seconds * 1000));

WeatherFocus roadPassage(RoadReport report, RoadAlert alert) {
  final stage = report.stages[alert.stage];
  final stop = stage.stops.where((s) => s['at'] == alert.at).firstOrNull;
  // Use the rider’s projection, not the bulletin coordinate beside the road.
  final at = alert.at.clamp(0.0, stage.meters.last);
  final i = stage.meters.indexWhere((m) => m >= at, 1);
  final a = stage.meters[i - 1], b = stage.meters[i];
  final point = stage.path[i - 1].to(stage.path[i], (at - a) / (b - a));
  return WeatherFocus(
    title: alert.title,
    name: alert.place.isEmpty ? alert.title : alert.place,
    meters: stage.offset + alert.at,
    point: point.coordinates,
    passage: alert.passage,
    lines: [
      for (final section in report.stages)
        [for (final p in section.path) p.coordinates],
    ],
    hours: stop?['hours'],
  );
}

Future<void> openGuidePassage(
  BuildContext context, {
  required GuideHazard hazard,
  required GuideRoute route,
  required double at,
}) => openPassage(
  context,
  WeatherFocus(
    title: hazard.title,
    name: hazard.place.isEmpty ? hazard.title : hazard.place,
    meters: at,
    point: hazard.point.coordinates,
    passage: hazard.passage ~/ 1000,
    lines: [
      [for (final p in route.path) p.coordinates],
    ],
  ),
);

enum _Layer { forecast, radar }

Future<void> openPassage(BuildContext context, WeatherFocus focus) async {
  final layer = await showRideSheet<_Layer>(
    context: context,
    builder: (sheet) => SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RideSheetHeader(
            title: focus.title,
            subtitle:
                '${passageKm(focus.meters)} · Passage prévu à ${passageTime(focus.passage)}',
          ),
          RideSheetOption(
            icon: Icons.cloud_outlined,
            title: 'Prévision au passage',
            subtitle: focus.hours == null
                ? 'Open-Meteo recevra ce point du tracé arrondi à 0,01°.'
                : 'Open-Meteo · Prévision déjà chargée',
            onTap: () => Navigator.pop(sheet, _Layer.forecast),
          ),
          RideSheetOption(
            icon: Icons.radar_rounded,
            title: 'Radar des précipitations',
            subtitle: 'Observations des 2 dernières heures. RainViewer reçoit la zone affichée.',
            onTap: () => Navigator.pop(sheet, _Layer.radar),
          ),
        ],
      ),
    ),
  );
  if (layer == null ||
      !context.mounted ||
      ModalRoute.isCurrentOf(context) != true) {
    return;
  }
  if (layer == _Layer.radar) {
    await openPassageRadar(context, focus);
  } else {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RouteWeatherScreen.passage(focus: focus),
      ),
    );
  }
}
