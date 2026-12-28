import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';

import '../type/user_journey.dart';
import 'ride_comparison.dart';
import 'ride_summary.dart';
import 'turn_profile.dart';

class RideDebrief extends StatefulWidget {
  final UserJourney journey;
  final String? rider;
  final Widget? personalBalance;
  final Future<List<RideSummary>> Function(int) load;

  const RideDebrief({
    super.key,
    required this.journey,
    required this.load,
    this.rider,
    this.personalBalance,
  });

  @override
  State<RideDebrief> createState() => _RideDebriefState();
}

class _RideDebriefState extends State<RideDebrief> {
  late Future<List<RideSummary>> request = widget.load(widget.journey.id);

  void refresh() {
    setState(() {
      request = widget.load(widget.journey.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    return FutureBuilder<List<RideSummary>>(
      future: request,
      builder: (context, snapshot) {
        final rows = snapshot.data ?? [];
        final subject =
            rows.firstOrNull ?? RideSummary.local(widget.journey, widget.rider);
        final loading = snapshot.connectionState != ConnectionState.done;
        final unavailable =
            snapshot.error is DioException &&
            const [
              403,
              404,
            ].contains((snapshot.error as DioException).response?.statusCode);
        return DefaultTabController(
          length: 2,
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: c.onPrimary.withValues(alpha: .05),
                  borderRadius: BorderRadius.circular(28),
                ),
                padding: const EdgeInsets.all(4),
                child: TabBar(
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerHeight: 0,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  labelColor: c.secondary,
                  unselectedLabelColor: c.onPrimaryContainer,
                  indicator: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    color: c.secondary.withValues(alpha: .12),
                    border: Border.all(
                      color: c.secondary.withValues(alpha: .35),
                    ),
                  ),
                  tabs: const [
                    Tab(child: FittedBox(child: Text('Bilan moto'))),
                    Tab(child: FittedBox(child: Text('Comparer'))),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 2,
                child: loading ? const LinearProgressIndicator() : null,
              ),
              Expanded(
                child: ContentReveal(
                  ready: !loading || rows.isNotEmpty,
                  child: TabBarView(
                    children: [
                      RideReport(
                        personalBalance: subject.mine
                            ? widget.personalBalance
                            : null,
                        journey: widget.journey,
                        ride: subject,
                        loading: loading,
                      ),
                      if (rows.length > 1)
                        RideComparison(
                          key: ValueKey(rows),
                          subject: subject,
                          peers: rows.sublist(1),
                          refresh: loading ? null : refresh,
                        )
                      else if (loading)
                        const Center(child: Text('Chargement du groupe…'))
                      else
                        Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              spacing: 12,
                              children: [
                                Icon(
                                  Icons.groups_outlined,
                                  color: c.secondary,
                                  size: 38,
                                ),
                                Text(
                                  snapshot.hasError && !unavailable
                                      ? 'Comparaison indisponible'
                                      : 'Pas encore de comparaison',
                                  style: theme.textTheme.titleMedium,
                                  textAlign: TextAlign.center,
                                ),
                                Text(
                                  snapshot.hasError && !unavailable
                                      ? 'Votre bilan reste disponible. Vérifiez la connexion et réessayez.'
                                      : 'Il faut deux trajets terminés sur la même étape et faire partie de la sortie.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: c.onPrimaryContainer),
                                ),
                                OutlinedButton.icon(
                                  onPressed: refresh,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Actualiser'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The same report can be presented offline without requesting a club comparison.
class RideReport extends StatelessWidget {
  final RideSummary ride;
  final UserJourney journey;
  final bool loading;
  final Widget? personalBalance;
  const RideReport({
    super.key,
    this.personalBalance,
    required this.ride,
    required this.journey,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final seconds = ride.seconds, distance = ride.distance;
    final moving = ride.moving, stopped = ride.stopped;
    final elevations = [
      if (ride.gain != null) ('Dénivelé positif', '${ride.gain!.round()} m'),
      if (journey.totalElevationLoss != null)
        ('Descente', '${journey.totalElevationLoss!.round()} m'),
      if (ride.summit != null) ('Point culminant', '${ride.summit!.round()} m'),
      if (journey.minElevation != null)
        ('Point bas', '${journey.minElevation!.round()} m'),
    ];
    final sensors = [
      if (journey.avgSpeed != null) ('Vitesse moyenne', journey.avgSpeedLabel),
      if (journey.maxSpeed != null) ('Vitesse maximale', journey.maxSpeedLabel),
      if ((journey.maxGForce ?? 0) > 0) ...[
        if (journey.avgGForce != null)
          ('Accélération moyenne', journey.avgGForceLabel.replaceAll('.', ',')),
        ('Pic d’accélération', journey.maxGForceLabel.replaceAll('.', ',')),
      ],
    ];
    return ListView(
      padding: const EdgeInsets.only(top: 6, bottom: 20),
      children: [
        Row(
          children: [
            Icon(Icons.two_wheeler_rounded, color: c.secondary, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(journey.dateLabel, style: theme.textTheme.bodySmall),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            if (distance != null)
              Text(
                rideDistance(distance),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            if (seconds != null)
              Text(rideTime(seconds), style: theme.textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 12),
        if (ride.turns != null)
          TurnProfile(ride: ride)
        else if (!loading)
          Text(
            'Tracé insuffisant ou indisponible pour estimer les virages.',
            style: theme.textTheme.bodySmall,
          ),
        if (moving != null && stopped != null) ...[
          _heading(context, Icons.timer_outlined, 'Temps de route'),
          if (moving + stopped > 0)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                minHeight: 8,
                value: moving / (moving + stopped),
                color: c.secondary,
                backgroundColor: HollyTheme.scheduled(theme.brightness),
                semanticsLabel: 'Part du temps en mouvement',
              ),
            ),
          const SizedBox(height: 10),
          _value(context, 'En selle', rideTime(moving), dot: c.secondary),
          _value(
            context,
            'À l’arrêt',
            rideTime(stopped),
            dot: HollyTheme.scheduled(theme.brightness),
          ),
          if (ride.pauses != null)
            _value(context, 'Pauses ≥ 1 min', '${ride.pauses}'),
          if ((ride.unknown ?? 0) > 0)
            _value(context, 'Signal inexploitable', rideTime(ride.unknown!)),
        ],
        if (elevations.isNotEmpty) ...[
          _heading(context, Icons.landscape_outlined, 'Relief'),
          for (final (label, value) in elevations)
            _value(context, label, value),
        ],
        if (personalBalance != null) ...[
          const SizedBox(height: 16),
          personalBalance!,
        ],
        if (sensors.isNotEmpty && ride.mine)
          ExpansionTile(
            title: const Text('Mes capteurs'),
            tilePadding: EdgeInsets.zero,
            children: [
              for (final (label, value) in sensors)
                _value(context, label, value),
            ],
          ),
        if (ride.turns != null || moving != null)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Comment lire le bilan ?'),
            children: [
              Text(
                'Le GPS estime les virages à partir de 35° de changement de direction, dont les épingles à partir de 135°. Les ronds-points peuvent aussi être comptés. Le tracé est divisé en 12 portions de même distance.\n\nSous 5,4 km/h, le temps compte comme un arrêt. Une minute continue compte pour une pause. Les interruptions GPS de plus de 30 secondes sont exclues du temps de roulage et des arrêts.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
      ],
    );
  }

  Widget _heading(BuildContext context, IconData icon, String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 12),
    child: Row(
      spacing: 8,
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.secondary),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
    ),
  );

  Widget _value(
    BuildContext context,
    String label,
    String value, {
    Color? dot,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      spacing: 8,
      children: [
        if (dot != null) Icon(Icons.circle, size: 8, color: dot),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
}
