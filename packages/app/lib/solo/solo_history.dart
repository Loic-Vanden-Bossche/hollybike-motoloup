import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/user_journey/widgets/ride_history_tile.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_ride.dart';

class SoloRidePreview extends StatelessWidget {
  const SoloRidePreview(this.ride, {super.key});
  final SoloRide ride;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(15),
    child: ride.saved
        ? SavedPreview(
            identity: ride.previewIdentity,
            placeholder: _placeholder(context, ride),
            builder: (key) => _Preview(ride, cacheKey: key),
          )
        : _Preview(ride, key: ValueKey(ride.count)),
  );
}

class CurrentSoloRide extends StatelessWidget {
  const CurrentSoloRide(
    this.ride, {
    super.key,
    required this.running,
    required this.onOpen,
  });
  final SoloRide ride;
  final bool running;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => RideHistoryTile(
    date: ride.date,
    title: ride.name,
    subtitle: ride.full
        ? 'Journal plein'
        : running
        ? 'GPS actif'
        : 'En pause',
    meters: ride.meters,
    seconds: ride.seconds,
    preview: SoloRidePreview(ride),
    onTap: onOpen,
    details: [RideStat.ascent(ride.ascent)],
    actionLabel: ride.full
        ? 'Terminer'
        : running
        ? 'Suivi GPS'
        : 'Reprendre',
  );
}

class EmptySoloHistory extends StatelessWidget {
  const EmptySoloHistory({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          'Partez en balade libre ou préparez votre itinéraire. Les tracés sont sauvegardés sur votre compte privé. Les photos restent sur ce téléphone.',
        ),
      ],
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
