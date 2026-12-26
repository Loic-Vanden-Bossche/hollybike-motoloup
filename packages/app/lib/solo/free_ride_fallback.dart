import 'dart:async';

import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_ride.dart';
import 'solo_trace.dart' show soloDuration;

/// Keep the recorder usable when the Ride document cannot be opened.
class FreeRideFallback extends StatefulWidget {
  const FreeRideFallback({
    super.key,
    required this.library,
    required this.ride,
    required this.onGuide,
    required this.onRetry,
  });

  final OfflineLibrary library;
  final SoloRide ride;
  final VoidCallback onGuide;
  final VoidCallback? onRetry;

  @override
  State<FreeRideFallback> createState() => _FreeRideFallbackState();
}

class _FreeRideFallbackState extends State<FreeRideFallback> {
  Timer? _expiry;
  int? _sample;

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  // Expire the last speed even if the recorder stops emitting fixes.
  bool _fresh(SoloRide ride) {
    final fix = ride.journal?.fixes.lastOrNull;
    if (fix == null || ride.breaks.lastOrNull == ride.count) return false;
    final age = DateTime.now().millisecondsSinceEpoch - fix.first;
    // Journal accuracy is stored in decimetres. Match the Ride dashboard.
    if (fix[4] > 650 || age < -3000 || age >= 12000) return false;
    if (_sample != fix.first) {
      _sample = fix.first;
      _expiry?.cancel();
      _expiry = Timer(
        Duration(milliseconds: 12000 - age),
        () => setState(() {}),
      );
    }
    return _expiry?.isActive == true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ride · Balade libre')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListenableBuilder(
            listenable: widget.library,
            builder: (context, _) => _dashboard(context),
          ),
        ),
      ),
    ),
  );

  Widget _dashboard(BuildContext context) {
    final ride = widget.ride;
    final library = widget.library;
    final active =
        !library.closed && !ride.saved && library.active == ride.journal;
    final fresh = active && _fresh(ride);
    final speed = ride.speed;
    final moving = (speed ?? 0) > 5;
    final stopped = fresh && speed != null && !moving;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = !active
        ? 'Enregistrement interrompu'
        : fresh
        ? 'GPS actif'
        : 'Recherche du signal GPS';

    Widget metric(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        Text(value, style: theme.textTheme.titleMedium),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(RideSpacing.inset),
      children: [
        Text('Carte indisponible', style: theme.textTheme.titleMedium),
        const SizedBox(height: RideSpacing.gap),
        Container(
          padding: const EdgeInsets.all(RideSpacing.inset),
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: RideSpacing.small,
                children: [
                  Icon(
                    fresh ? Icons.gps_fixed : Icons.gps_off_rounded,
                    color: fresh ? colors.secondary : colors.tertiary,
                  ),
                  Expanded(
                    child: Text(status, style: theme.textTheme.titleSmall),
                  ),
                ],
              ),
              const SizedBox(height: RideSpacing.gap),
              Text(
                fresh && speed != null ? '${speed.round()} km/h' : '— km/h',
                style: theme.textTheme.titleLarge,
              ),
              const Divider(height: 28),
              Wrap(
                spacing: RideSpacing.section,
                runSpacing: RideSpacing.gap,
                children: [
                  metric(
                    'Distance',
                    ride.meters < 1000
                        ? '${ride.meters} m'
                        : kilometers(ride.meters),
                  ),
                  metric('Durée', soloDuration(ride.seconds)),
                  metric('Dénivelé +', '${ride.ascent} m'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: RideSpacing.inset),
        if (!active)
          const Text('Revenez à la balade pour reprendre le GPS.')
        else ...[
          FilledButton.icon(
            onPressed: stopped ? widget.onGuide : null,
            icon: const Icon(Icons.navigation_rounded),
            label: const Text('Choisir une destination'),
          ),
          if (widget.onRetry != null) ...[
            const SizedBox(height: RideSpacing.gap),
            OutlinedButton.icon(
              onPressed: moving ? null : widget.onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Réessayer la carte'),
            ),
          ],
          if (moving)
            const Padding(
              padding: EdgeInsets.only(top: RideSpacing.gap),
              child: Text(
                'Commandes disponibles à l’arrêt.',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ],
    );
  }
}
