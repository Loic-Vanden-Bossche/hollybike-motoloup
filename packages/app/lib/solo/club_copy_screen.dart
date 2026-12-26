import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/user_journey/debrief/ride_summary.dart'
    show rideDistance;
import 'package:material_ui/material_ui.dart';

import 'club_copy.dart';
import 'solo_plan.dart';

class ClubCopyScreen extends StatefulWidget {
  final List<Point> trace;
  final List<int> breaks;
  final ClubCopy? pending;

  const ClubCopyScreen({
    super.key,
    required this.trace,
    required this.breaks,
    this.pending,
  });

  @override
  State<ClubCopyScreen> createState() => _ClubCopyScreenState();
}

class _ClubCopyScreenState extends State<ClubCopyScreen> {
  late ClubCopy _copy = widget.pending ?? _select(250, 250);

  ClubCopy _select(int start, int end) =>
      ClubCopy(widget.trace, widget.breaks, startRadius: start, endRadius: end);

  void _zoom() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Tracé partagé')),
          body: SafeArea(
            child: InteractiveViewer(
              maxScale: 12,
              child: RoutePreview(lines: _copy.lines, cacheOnly: true),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final count = _copy.lines.length;
    final pending = widget.pending != null;
    final unmasked = _copy.startRadius == 0 && _copy.endRadius == 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Copie pour le club')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(RideSpacing.inset),
                    children: [
                      _preview(theme),
                      const SizedBox(height: RideSpacing.section),
                      Text(
                        'Masquer mon domicile',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: RideSpacing.small),
                      Text(
                        pending
                            ? 'La copie a déjà commencé. Les zones sont verrouillées pour conserver les mêmes tronçons.'
                            : 'Réglez la zone à masquer autour du départ et de l’arrivée. Les portions qui la traversent seront retirées.',
                      ),
                      const SizedBox(height: RideSpacing.gap),
                      Card(
                        margin: EdgeInsets.zero,
                        color: c.primaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(RideSpacing.inset),
                          child: Column(
                            children: [
                              _radius(
                                'Départ',
                                _copy.startRadius,
                                (v) => _select(v, _copy.endRadius),
                              ),
                              const Divider(height: 20),
                              _radius(
                                'Arrivée',
                                _copy.endRadius,
                                (v) => _select(_copy.startRadius, v),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_copy.reentered || unmasked)
                        Padding(
                          padding: const EdgeInsets.only(top: RideSpacing.gap),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              unmasked
                                  ? 'Le départ et l’arrivée sont visibles. Vérifiez que le tracé ne révèle pas votre domicile.'
                                  : 'Le tracé repasse dans une zone masquée. Ces passages sont également retirés.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: c.tertiary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: RideSpacing.inset),
                      Text(
                        pending
                            ? 'Seules les étapes manquantes seront envoyées au club.'
                            : 'À la création du brouillon, seul ce tracé sera copié au club. La balade originale, ses photos, ses horaires GPS et la moto restent privés.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.end,
                    spacing: RideSpacing.gap,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Annuler'),
                      ),
                      FilledButton(
                        onPressed: count == 0
                            ? null
                            : () => Navigator.pop(context, _copy),
                        child: Text(pending ? 'Reprendre' : 'Continuer'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview(ThemeData theme) {
    final count = _copy.lines.length;
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      child: count == 0
          ? Semantics(
              liveRegion: true,
              child: Container(
                constraints: const BoxConstraints(minHeight: 244),
                padding: const EdgeInsets.all(RideSpacing.section),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.location_off_outlined,
                      size: 36,
                      color: theme.colorScheme.tertiary,
                    ),
                    const SizedBox(height: RideSpacing.gap),
                    Text(
                      'Aucun tronçon à partager',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const Text(
                      'Réduisez les rayons pour conserver une partie du tracé.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 190,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RoutePreview(lines: _copy.lines, cacheOnly: true),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: IconButton.filled(
                          tooltip: 'Agrandir le tracé partagé',
                          icon: const Icon(Icons.open_in_full_rounded),
                          onPressed: _zoom,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(RideSpacing.inset),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      '${rideDistance(_copy.meters)} · $count tronçon${count > 1 ? 's' : ''}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _radius(String label, int meters, ClubCopy Function(int) update) {
    final theme = Theme.of(context), c = theme.colorScheme;
    const values = ClubCopy.radii;
    String describe(int v) => v == 0 ? 'Désactivé' : rideDistance(v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: RideSpacing.small,
          children: [
            Text(label, style: theme.textTheme.titleSmall),
            Text(
              describe(meters),
              style: theme.textTheme.titleSmall?.copyWith(
                color: meters == 0 ? c.tertiary : c.secondary,
              ),
            ),
          ],
        ),
        if (widget.pending == null)
          Semantics(
            label: '$label, rayon masqué',
            child: Slider(
              activeColor: c.secondary,
              inactiveColor: c.secondaryContainer,
              value: values.indexOf(meters).toDouble(),
              divisions: values.length - 1,
              max: values.length - 1.0,
              semanticFormatterCallback: (v) => describe(values[v.round()]),
              onChanged: (v) {
                final value = values[v.round()];
                if (value != meters) setState(() => _copy = update(value));
              },
            ),
          ),
      ],
    );
  }
}
