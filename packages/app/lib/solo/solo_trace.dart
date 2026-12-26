import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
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
  const SoloTrace({
    super.key,
    required this.path,
    required this.recorded,
    required this.title,
    this.breaks = const [],
  });

  Future<void> _map(BuildContext context, List<Point> track) async {
    final lines = sections(track, track == recorded ? breaks : const []);
    if (lines.isEmpty) return;
    final index = lines.length == 1
        ? 0
        : await showModalBottomSheet<int>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (sheet) => ListView.builder(
              shrinkWrap: true,
              itemCount: lines.length,
              itemBuilder: (_, i) => ListTile(
                leading: const Icon(Icons.route_outlined),
                title: Text('Tronçon ${i + 1} sur ${lines.length}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(sheet).pop(i),
              ),
            ),
          );
    if (!context.mounted || index == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: RideMap(
              fileUrl: null,
              localGeoJson: geometry(lines[index]),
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
