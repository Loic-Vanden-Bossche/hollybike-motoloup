import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart'
    show rideDistance;
import 'package:material_ui/material_ui.dart';

import 'solo_plan.dart';

String soloDuration(int seconds) {
  final hours = seconds ~/ 3600, minutes = seconds ~/ 60 % 60;
  if (hours == 0) return '$minutes min ${seconds % 60} s';
  return '$hours h ${minutes.toString().padLeft(2, '0')} min';
}

class SoloTrace extends StatelessWidget {
  final List<Point> path, recorded;
  final List<int> breaks;
  final String title;
  final bool cacheOnly, cycling, dashedPlan;
  final String Function(List<Point> section)? replay;
  final VoidCallback? onReport;
  const SoloTrace({
    super.key,
    required this.path,
    required this.recorded,
    required this.title,
    this.breaks = const [],
    this.cacheOnly = false,
    this.cycling = false,
    this.dashedPlan = false,
    this.replay,
    this.onReport,
  });

  Future<void> _map(BuildContext context, List<Point> track) async {
    final lines = sections(track, track == recorded ? breaks : const []);
    if (lines.isEmpty) return;
    final index = lines.length == 1
        ? 0
        : await showRideSheet<int>(
            context: context,
            builder: (sheet) => ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: lines.length + 1,
              itemBuilder: (_, row) {
                if (row == 0) {
                  return RideSheetHeader(
                    title: 'Choisir un tronçon',
                    subtitle: title,
                    icon: Icons.route_rounded,
                  );
                }
                final line = lines[row - 1];
                var distance = 0.0;
                for (var i = 1; i < line.length; i++) {
                  distance += metersBetween(line[i - 1], line[i]);
                }
                return RideSheetOption(
                  icon: Icons.map_outlined,
                  title: 'Tronçon $row sur ${lines.length}',
                  subtitle: rideDistance(distance),
                  onTap: () => Navigator.pop(sheet, row - 1),
                );
              },
            ),
          );
    if (!context.mounted || index == null) return;
    final section = lines[index];
    final source = track == recorded ? replay?.call(section) : null;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              if (onReport != null)
                IconButton(
                  tooltip: cycling ? 'Bilan vélo' : 'Bilan moto',
                  onPressed: onReport,
                  icon: const Icon(Icons.insights_rounded),
                ),
            ],
          ),
          body: SafeArea(
            child: RideMap(
              fileUrl: null,
              localGeoJson: source ?? geometry(section),
              title: title,
              onReady: () {},
              onFallback: () {},
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasRide = recorded.length >= 2;
    final track = hasRide ? recorded : path;
    final lines = hasRide && breaks.isNotEmpty
        ? sections(recorded, breaks)
        : [track];
    final c = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: track.length < 2
          ? HomeLandscape(now: DateTime.now(), sky: Sky.clear)
          : Material(
              color: c.primaryContainer,
              child: InkWell(
                onTap: () => _map(context, track),
                child: Stack(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height: 208,
                      child: RoutePreview(
                        lines: lines,
                        dashed: dashedPlan,
                        cacheOnly: cacheOnly,
                        plan: hasRide && path.length >= 2 ? [path] : const [],
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 10,
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: c.surface,
                        foregroundColor: c.secondary,
                        child: const Icon(
                          Icons.open_in_full_rounded,
                          size: 17,
                          semanticLabel: 'Ouvrir la carte',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
