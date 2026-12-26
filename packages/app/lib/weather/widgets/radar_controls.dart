import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'radar_playback.dart';

String radarTime(int time, {bool date = false}) {
  final when = DateTime.fromMillisecondsSinceEpoch(time * 1000);
  return DateFormat(date ? "HH 'h' mm · dd/MM" : 'HH:mm').format(when);
}

class RadarControls extends StatelessWidget {
  const RadarControls({
    super.key,
    required this.player,
    required this.refresh,
    required this.settings,
  });
  final RadarPlayback player;
  final VoidCallback refresh, settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final timeline = player.timeline!;
    final times = timeline.times;
    final i = player.index.clamp(0, times.length - 1);
    final past = i < times.length - 1;
    final stale = timeline.stale;
    final expired = timeline.expired;
    final text = player.failed
        ? 'Image indisponible'
        : expired
        ? 'Images expirées'
        : stale
        ? 'Radar en retard'
        : 'Précipitations';
    final last = player.shown;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: player.failed || stale
                            ? c.tertiary
                            : c.onPrimary,
                      ),
                    ),
                    if (last != null && !expired)
                      Text(
                        'Observé à ${radarTime(last, date: true)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.onPrimaryContainer,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Réglages et légende',
                icon: const Icon(Icons.tune_rounded),
                onPressed: settings,
              ),
              IconButton(
                tooltip: 'Actualiser le radar',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: refresh,
              ),
            ],
          ),
          if (!expired && times.length > 1) ...[
            Row(
              children: [
                IconButton.filled(
                  tooltip: player.playing
                      ? 'Mettre en pause'
                      : 'Lire les observations',
                  style: IconButton.styleFrom(
                    backgroundColor: c.secondary,
                    foregroundColor: c.onSecondary,
                    minimumSize: const Size.square(46),
                  ),
                  icon: Icon(
                    player.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 28,
                  ),
                  onPressed: player.toggle,
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      activeTrackColor: c.secondary,
                      inactiveTrackColor: c.secondary.withValues(alpha: .17),
                      thumbColor: c.secondary,
                    ),
                    child: Slider(
                      min: 0,
                      max: times.length - 1.0,
                      divisions: times.length - 1,
                      label: radarTime(times[i]),
                      value: i.toDouble(),
                      semanticFormatterCallback: (n) =>
                          radarTime(times[n.round()], date: true),
                      onChanged: (n) =>
                          player.select(n.round(), dragging: true),
                      onChangeEnd: (n) => player.select(n.round()),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dernière image',
                  icon: const Icon(Icons.skip_next_rounded),
                  onPressed: past || player.playing
                      ? () => player.select(times.length - 1)
                      : null,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    radarTime(times.first),
                    style: theme.textTheme.bodySmall,
                  ),
                  Flexible(
                    child: Text(
                      past ? radarTime(times[i]) : 'Dernière image',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: c.secondary,
                      ),
                    ),
                  ),
                  Text(radarTime(times.last), style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          const _Scale(),
          const RadarCredits(),
        ],
      ),
    );
  }
}

class _Scale extends StatelessWidget {
  const _Scale({this.snow = false});
  final bool snow;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.bodySmall;
    return Row(
      spacing: 10,
      children: [
        Text(snow ? 'Neige faible' : 'Pluie faible', style: text),
        Expanded(
          child: Container(
            height: 7,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                colors: snow
                    ? const [
                        Color(0xffbfffff),
                        Color(0xff85c5ff),
                        Color(0xff3272ff),
                        Color(0xff0032ff),
                      ]
                    : const [
                        Color(0xff51c5e8),
                        Color(0xff0091ca),
                        Color(0xff004e78),
                        Color(0xffffd200),
                        Color(0xffff9500),
                        Color(0xffe62800),
                        Color(0xff8f0000),
                        Color(0xffff95ff),
                      ],
              ),
            ),
          ),
        ),
        Text('Forte', style: text),
      ],
    );
  }
}

class RadarCredits extends StatelessWidget {
  const RadarCredits({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        for (final (label, url) in const [
          ('RainViewer', 'https://www.rainviewer.com/'),
          ('OpenFreeMap', 'https://openfreemap.org/'),
          ('© OpenMapTiles', 'https://openmaptiles.org/'),
          ('© OSM', 'https://www.openstreetmap.org/copyright'),
        ])
          InkWell(
            onTap: () =>
                launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: c.onPrimaryContainer,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        Text(
          'Mapzen',
          style: TextStyle(fontSize: 10, color: c.onPrimaryContainer),
        ),
      ],
    );
  }
}

class RadarSettings extends StatefulWidget {
  const RadarSettings({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final double value;
  final ValueChanged<double> onChanged;
  @override
  State<RadarSettings> createState() => _RadarSettingsState();
}

class _RadarSettingsState extends State<RadarSettings> {
  late double value = widget.value;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Text(
          'Opacité · ${(value * 100).round()} %',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          min: .2,
          max: 1,
          activeColor: c.secondary,
          value: value,
          semanticFormatterCallback: (v) => '${(100 * v).round()} %',
          onChanged: (v) {
            setState(() => value = v);
            widget.onChanged(v);
          },
        ),
        const _Scale(),
        const _Scale(snow: true),
        const Text(
          'Les zones grisées sont hors couverture radar. Une zone sans écho ne garantit pas une route sèche.',
        ),
        const Text(
          'Les images assemblées par RainViewer couvrent les deux dernières heures, par pas de 10 min. L’heure affichée est celle du téléphone.',
        ),
        const Text(
          'Pour anticiper votre passage, consultez les prévisions du parcours. Les alertes météo sont des estimations, indépendantes des vigilances officielles.',
        ),
        const RadarCredits(),
      ],
    );
  }
}
