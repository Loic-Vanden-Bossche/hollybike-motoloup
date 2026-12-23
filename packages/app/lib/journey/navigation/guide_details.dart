import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'guide_scene.dart';
import 'guide_session.dart';

/// Part of the active guidance page, so GPS keeps running and a new moving
/// fix can immediately return the rider to the next instruction.
class GuideDetails extends StatelessWidget {
  final GuideScene scene;
  final GuideSession session;
  final bool day, online, onlineMap;
  final bool mapUnavailable;
  final VoidCallback onClose, onRefresh;
  final ValueChanged<bool> onMap, onWeather;
  final VoidCallback? onGroup, onFuel;

  const GuideDetails({
    super.key,
    required this.scene,
    required this.session,
    required this.day,
    required this.online,
    required this.onlineMap,
    this.mapUnavailable = false,
    required this.onClose,
    required this.onRefresh,
    required this.onMap,
    required this.onWeather,
    this.onGroup,
    this.onFuel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = day ? HollyTheme.light : HollyTheme.dark;
    final c = theme.colorScheme;
    final weather = scene.weather;
    final signals = {for (final m in scene.signals) m.id: m};
    final here = session.fresh(DateTime.now().millisecondsSinceEpoch)
        ? session.fix?.point
        : null;
    final info = TextStyle(
      color: c.onPrimaryContainer,
      fontSize: 13,
      height: 1.4,
    );
    Widget section(String title, List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Material(
          color: c.primaryContainer,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
    Widget line(
      IconData icon,
      String title,
      String detail, {
      bool urgent = false,
    }) => ListTile(
      leading: Icon(icon, color: urgent ? c.error : c.secondary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: detail.isEmpty ? null : Text(detail, style: info),
    );
    final crewIds = {for (final r in scene.riders) r.member.id};
    final status = <String>[
      if (weather?.gust != null) 'Rafales ${weather!.gust!.round()} km/h',
      if (weather?.rain != null)
        '${weather!.rain!.toStringAsFixed(1).replaceFirst('.', ',')} mm en 1 h',
    ];
    return Theme(
      data: theme,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) onClose();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Retour au guidage',
              onPressed: onClose,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            title: const FittedBox(child: Text('Mon trajet')),
            actions: [
              if (online && !session.arrived)
                IconButton(
                  tooltip: 'Actualiser les conditions',
                  onPressed: scene.loading ? null : onRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                if (onGroup != null || onFuel != null)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (onGroup != null)
                        FilledButton.icon(
                          onPressed: onGroup,
                          icon: const Icon(Icons.groups_rounded),
                          label: const Text('Mon groupe'),
                        ),
                      if (onFuel != null)
                        FilledButton.tonalIcon(
                          onPressed: onFuel,
                          icon: const Icon(Icons.local_gas_station_rounded),
                          label: const Text('Stations'),
                        ),
                    ],
                  ),
                if (scene.range != null)
                  line(
                    Icons.local_gas_station_rounded,
                    'Autonomie estimée · ${guideDistance(scene.range!)}',
                    scene.beforeReserve! <= 0
                        ? 'Réserve estimée atteinte. Vérifiez la jauge de votre moto.'
                        : '${guideDistance(scene.beforeReserve!)} avant réserve selon votre dernière saisie, hors détours.',
                    urgent: scene.beforeReserve! <= 0,
                  ),
                if (online)
                  section('Carte et météo', [
                    SwitchListTile(
                      value: onlineMap,
                      onChanged: onMap,
                      title: const Text('Carte en relief'),
                      subtitle: Text(
                        mapUnavailable
                            ? 'Fond de carte indisponible. Le guidage continue sur le tracé local. Désactivez puis réactivez la carte pour réessayer.'
                            : 'Charge les fonds de carte de la zone traversée en ligne. Le tracé reste disponible sans réseau.',
                        style: info,
                      ),
                    ),
                    if (!session.arrived)
                      SwitchListTile(
                        value: scene.weatherEnabled,
                        onChanged: onWeather,
                        title: const Text('Météo sur le trajet'),
                        subtitle: Text(
                          'Pour ce guidage, Open-Meteo reçoit des points du tracé arrondis à 0,01°. Aucune position du groupe ne lui est envoyée.',
                          style: info,
                        ),
                      ),
                    if (scene.weatherEnabled && !session.arrived)
                      line(
                        Icons.cloud_outlined,
                        weather?.summary ??
                            (scene.loading
                                ? 'Prévisions en cours…'
                                : 'Météo indisponible'),
                        status.join(' · '),
                      ),
                  ]),
                if (scene.hasCrew)
                  section('Mon groupe de rythme', [
                    if (!scene.connected)
                      line(
                        Icons.cloud_off_outlined,
                        'Suivi interrompu',
                        'Les positions ne sont plus vérifiées.',
                      ),
                    if (scene.connected && scene.riders.isEmpty)
                      line(
                        Icons.location_off_outlined,
                        'Aucune position récente',
                        'Seuls les pilotes qui partagent leur position apparaissent.',
                      ),
                    for (final p in scene.riders)
                      line(
                        Icons.two_wheeler_rounded,
                        p.member.name,
                        [
                          p.member.role,
                          if (here != null)
                            '${guideDistance(here.distance(p.point))} à vol d’oiseau',
                          ?rideSignals[signals[p.member.id]?.signal],
                        ].join(' · '),
                        urgent: signals[p.member.id]?.needsHelp == true,
                      ),
                    for (final m in scene.signals.where(
                      (m) => !crewIds.contains(m.id),
                    ))
                      line(
                        Icons.chat_bubble_outline_rounded,
                        m.name,
                        rideSignals[m.signal] ?? '',
                        urgent: m.needsHelp,
                      ),
                    for (final a in scene.alerts.where(
                      (a) => a.id.startsWith('crew-'),
                    ))
                      line(a.icon, a.title, a.detail, urgent: true),
                  ]),
                if (online && !session.arrived)
                  section('Trafic et risques à venir', [
                    if (scene.loading) const LinearProgressIndicator(),
                    line(
                      Icons.traffic_rounded,
                      scene.trafficAvailable
                          ? 'Bulletin routier DIR'
                          : scene.loading
                          ? 'Vérification en cours…'
                          : 'Trafic indisponible',
                      [
                        if (scene.trafficAvailable && scene.loadedAt != null)
                          'Consulté à ${guideClock(scene.loadedAt!)}',
                        'Bison Futé · Couverture partielle du réseau français. Les avis peuvent concerner une voie voisine ou le sens opposé.',
                      ].join(' · '),
                    ),
                    if (here == null ||
                        session.off ||
                        session.checkingDirection)
                      line(
                        Icons.gps_off_rounded,
                        'Alertes du trajet en attente',
                        'Le guidage doit retrouver votre position sur le tracé.',
                      )
                    else if (scene.trafficAvailable && scene.hazards.isEmpty)
                      line(
                        Icons.info_outline_rounded,
                        'Aucun avis détecté à proximité du tracé',
                        'Horizon de 30 km au maximum, selon les données disponibles.',
                      ),
                    for (final h in scene.hazards)
                      line(
                        h.weather
                            ? Icons.thunderstorm_rounded
                            : Icons.warning_amber_rounded,
                        '${h.title} · ${h.distance < 30 ? 'ici' : guideDistance(h.distance)}',
                        [
                          if (h.place.isNotEmpty) h.place,
                          if (h.details.isNotEmpty) h.details,
                          '${h.weather ? 'Open-Meteo' : 'Bison Futé'} · passage estimé à ${guideClock(h.passage)}',
                        ].join(' · '),
                        urgent: h.serious,
                      ),
                  ]),
                section('Feuille de route', [
                  if (scene.eta != null)
                    line(
                      Icons.schedule_rounded,
                      'Arrivée estimée à ${guideClock(scene.eta!)}',
                      'Pauses prévues incluses, hors trafic. Les portions sans horaire sont estimées à 50 km/h.',
                    ),
                  for (final s in session.upcomingStops)
                    line(
                      s.kind == 'fuel'
                          ? Icons.local_gas_station_rounded
                          : Icons.local_cafe_rounded,
                      s.label,
                      [
                        if (!session.off &&
                            !session.checkingDirection &&
                            here != null)
                          guideDistance(
                            session.remaining - session.original.length + s.at,
                          ),
                        if (s.pause > 0) 'Pause de ${s.pause} min',
                      ].join(' · '),
                    ),
                  line(
                    Icons.flag_rounded,
                    'Arrivée',
                    session.arrived
                        ? 'Destination atteinte'
                        : session.off
                        ? 'Hors du tracé'
                        : here == null || session.checkingDirection
                        ? 'Position en attente'
                        : guideDistance(session.remaining),
                  ),
                ]),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onClose,
                  icon: const Icon(Icons.navigation_rounded),
                  label: const Text('Retour au guidage'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
