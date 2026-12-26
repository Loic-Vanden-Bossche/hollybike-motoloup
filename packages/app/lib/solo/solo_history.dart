import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart';
import 'package:hollybike/user_journey/widgets/ride_history_section.dart';
import 'package:hollybike/user_journey/widgets/ride_history_tile.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_plan.dart';
import 'solo_ride.dart';

class SoloHistory extends StatelessWidget {
  const SoloHistory({
    super.key,
    required this.rides,
    required this.active,
    required this.onOpen,
    required this.onCreate,
  });

  final List<SoloRide> rides;
  final Recording? active;
  final ValueChanged<SoloRide> onOpen;
  final VoidCallback? onCreate;

  static final _month = DateFormat('MMMM yyyy', 'fr_FR');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: PreviewGallery(
            child: ListView.builder(
              key: const PageStorageKey('solo-history'),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              itemCount: rides.isEmpty ? 1 : rides.length + 2,
              itemBuilder: (_, index) {
                if (index == 0) return _Overview(rides);
                if (index > rides.length) {
                  return Text(
                    'OpenFreeMap · © OpenMapTiles · © OpenStreetMap',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  );
                }
                final ride = rides[index - 1];
                final date = ride.date;
                final previous = index == 1 ? null : rides[index - 2].date;
                final month =
                    date.month != previous?.month ||
                    date.year != previous?.year;
                final running = !ride.saved && ride.journal == active;
                final photos = ride.photos.length;
                final mode = switch (ride.mode) {
                  SoloMode.free => 'Balade libre',
                  SoloMode.destination => 'Destination',
                  SoloMode.loop => 'Boucle',
                };
                return Column(
                  key: ObjectKey(ride),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (month)
                      RideHistorySection(
                        capitalize(_month.format(date)),
                        first: index == 1,
                      ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: RideSpacing.gap),
                      child: RideHistoryTile(
                        date: date,
                        title: ride.name,
                        subtitle: ride.saved
                            ? mode
                            : running
                            ? 'GPS actif'
                            : 'En pause',
                        meters: ride.meters,
                        seconds: ride.seconds,
                        preview: ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: ride.saved
                              ? SavedPreview(
                                  identity: ride.previewIdentity,
                                  placeholder: _placeholder(context, ride),
                                  builder: (key) =>
                                      _Preview(ride, cacheKey: key),
                                )
                              : _Preview(ride, key: ValueKey(ride.count)),
                        ),
                        onTap: () => onOpen(ride),
                        details: [
                          RideStat.ascent(ride.ascent),
                          if (photos > 0)
                            RideStat(
                              icon: Icons.photo_library_outlined,
                              text: photos == 1 ? '1 photo' : '$photos photos',
                              tooltip: 'Photos sur ce téléphone',
                            ),
                        ],
                        actionLabel: ride.saved
                            ? 'Détails'
                            : running
                            ? 'Suivi GPS'
                            : 'Reprendre',
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        if (onCreate != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_road_rounded),
              label: const Text('Nouvelle balade'),
            ),
          ),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview(this.rides);
  final List<SoloRide> rides;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    if (rides.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: HomeLandscape(now: DateTime.now(), sky: Sky.clear),
          ),
          const SizedBox(height: 20),
          Text('Votre première balade', style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text(
            'Partez en balade libre ou préparez votre itinéraire. Vos tracés et vos photos restent dans le carnet privé de ce téléphone.',
          ),
        ],
      );
    }
    var meters = 0, seconds = 0;
    for (final ride in rides) {
      meters += ride.meters;
      seconds += ride.seconds;
    }
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.secondary.withValues(alpha: .30)),
        gradient: LinearGradient(
          colors: [c.secondaryContainer, c.primaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            spacing: 6,
            children: [
              Icon(Icons.lock_outline_rounded, color: c.secondary, size: 17),
              Flexible(
                child: Text(
                  'Carnet privé · Sur ce téléphone',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: c.secondary,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(rideDistance(meters), style: theme.textTheme.titleLarge),
              RideStat(
                icon: Icons.route_rounded,
                text: rides.length == 1
                    ? '1 balade'
                    : '${rides.length} balades',
                tooltip: 'Balades privées',
              ),
              RideStat(
                icon: Icons.schedule_rounded,
                text: rideTime(seconds),
                tooltip: 'Durée totale',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Widget _placeholder(
  BuildContext context,
  SoloRide ride, {
  bool missing = false,
}) {
  final c = Theme.of(context).colorScheme;
  return ColoredBox(
    color: c.secondaryContainer,
    child: Icon(
      !ride.saved
          ? Icons.gps_fixed_rounded
          : missing
          ? Icons.route_rounded
          : Icons.map_outlined,
      color: c.secondary,
      size: 32,
      semanticLabel: missing ? 'Tracé indisponible' : null,
    ),
  );
}

/// Reserve the thumbnail's space immediately and leave closed journals on
/// disk during a fling. Only the cells still mounted when scrolling settles
/// should start reading their GPS data.
class _Preview extends StatefulWidget {
  const _Preview(this.ride, {super.key, this.cacheKey});
  final String? cacheKey;
  final SoloRide ride;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late PreviewLines? _lines = widget.ride.cachedPreview;
  ScrollPosition? _position;
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading ||
        _lines != null ||
        (!widget.ride.saved && widget.ride.count < 2)) {
      return;
    }
    final position = Scrollable.of(context).position;
    if (_position == position) return;
    _position?.isScrollingNotifier.removeListener(_load);
    _position = position;
    position.isScrollingNotifier.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted || _position == null || _position!.isScrollingNotifier.value) {
      return;
    }
    _position!.isScrollingNotifier.removeListener(_load);
    _position = null;
    _loading = true;
    PreviewLines lines;
    try {
      lines = await widget.ride.preview();
    } catch (_) {
      // A damaged or missing journal should not hide the saved statistics.
      lines = const [];
    }
    if (mounted) setState(() => _lines = lines);
  }

  @override
  void dispose() {
    _position?.isScrollingNotifier.removeListener(_load);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lines = _lines;
    return lines == null || lines.isEmpty
        ? _placeholder(context, widget.ride, missing: lines?.isEmpty == true)
        : RoutePreview(lines: lines, compact: true, cacheKey: widget.cacheKey);
  }
}
