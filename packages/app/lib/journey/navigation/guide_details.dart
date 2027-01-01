import 'package:flutter/services.dart';
import 'package:hollybike/offline/guide_pack.dart';
import 'package:hollybike/offline/rescue/rescue_tools.dart';
import 'package:hollybike/journey/conditions/passage.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';

import '../loops/return_review.dart';
import 'guide_audio.dart';
import 'guide_conditions.dart';
import 'guide_scene.dart';
import 'guide_session.dart';

enum GuideSection { group, weather, traffic, fuel, stops }

/// Part of the active guidance page, so GPS keeps running and a new moving
/// fix can immediately return the rider to the next instruction.
class GuideDetails extends StatelessWidget {
  final GuidePack? saved;
  final ReturnResolver? onlineReturn;
  final VoidCallback? onLocalChange, onLocalRoute;
  final GuideSection? focus;
  final GuideScene scene;
  final GuideSession session;
  final ThemeData theme;
  final bool online, onlineMap;
  final bool mapUnavailable;
  final VoidCallback onClose, onRefresh;
  final ValueChanged<bool> onMap, onWeather;
  final bool radar;
  final ValueChanged<bool>? onRadar;
  final VoidCallback? onGroup, onFuel, onRemoveStop;
  final ValueChanged<GuideHazard>? onPassage;
  final GuideOptions options;
  final ValueChanged<GuideOptions>? onOptions;
  final VoidCallback? onRepeat;
  final bool backgroundSupported;
  final String? backgroundIssue;

  const GuideDetails({
    super.key,
    this.saved,
    this.onlineReturn,
    this.onLocalChange,
    this.onLocalRoute,
    this.focus,
    required this.scene,
    required this.session,
    required this.theme,
    required this.online,
    required this.onlineMap,
    this.mapUnavailable = false,
    required this.onClose,
    required this.onRefresh,
    required this.onMap,
    required this.onWeather,
    this.radar = false,
    this.onRadar,
    this.onGroup,
    this.onFuel,
    this.onPassage,
    this.onRemoveStop,
    this.options = const GuideOptions(),
    this.onOptions,
    this.onRepeat,
    this.backgroundSupported = false,
    this.backgroundIssue,
  });

  @override
  Widget build(BuildContext context) {
    final c = theme.colorScheme;
    final weather = scene.weather;
    bool show(GuideSection section) => focus == null || focus == section;
    final group = onGroup != null && show(GuideSection.group);
    final fuel = onFuel != null && show(GuideSection.fuel);
    final title = switch (focus) {
      GuideSection.group => 'Groupe',
      GuideSection.weather => 'Météo',
      GuideSection.traffic => 'Trafic',
      GuideSection.fuel => 'Carburant',
      GuideSection.stops => 'Étapes',
      null => 'Mon trajet',
    };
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
          padding: const EdgeInsets.only(top: 20, bottom: 8),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: c.secondary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        RideActions(children: children),
      ],
    );
    Widget line(
      IconData icon,
      String title,
      String detail, {
      bool urgent = false,
      VoidCallback? onTap,
    }) => ListTile(
      onTap: onTap,
      trailing: onTap == null
          ? null
          : Icon(Icons.chevron_right_rounded, color: c.secondary),
      leading: Icon(icon, color: urgent ? c.error : c.secondary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: detail.isEmpty ? null : Text(detail, style: info),
    );
    Widget hazard(GuideHazard h) => line(
      h.weather ? Icons.thunderstorm_rounded : Icons.warning_amber_rounded,
      '${h.title} · ${h.distance < 30 ? 'ici' : guideDistance(h.distance)}',
      [
        if (h.place.isNotEmpty) h.place,
        if (h.details.isNotEmpty) h.details,
        '${h.weather ? 'Open-Meteo' : 'Bison Futé'} · passage estimé à ${guideClock(h.passage)}',
        if (onPassage != null) 'Voir au ${passageKm(session.at + h.distance)}',
      ].join(' · '),
      onTap: onPassage == null ? null : () => onPassage!(h),
      urgent: h.serious,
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
        child: EventWorkspace(
          title: title,
          onBack: onClose,
          backTooltip: 'Retour au guidage',
          actions: [
            if (online &&
                !session.arrived &&
                (show(GuideSection.weather) || show(GuideSection.traffic)))
              IconButton(
                tooltip: 'Actualiser les conditions',
                onPressed: scene.loading ? null : onRefresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
          ],
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              if (session.original.cycling &&
                  focus == null &&
                  onOptions != null)
                section('Configurer le compteur', [
                  _GuideOption(
                    value: options.cycleSport,
                    title: const Text('Vue sportive'),
                    subtitle: Text(
                      options.cycleSport
                          ? 'Pente et montée restante'
                          : 'Vue balade · prochaine pause et relief',
                    ),
                    onChanged: (v) =>
                        onOptions!(options.copyWith(cycleSport: v)),
                  ),
                  _GuideOption(
                    value: options.vibrate,
                    title: const Text('Vibrer avant un virage'),
                    subtitle: const Text(
                      'Selon les réglages du téléphone, à moins de 30 m.',
                    ),
                    onChanged: (v) {
                      if (v) HapticFeedback.heavyImpact();
                      onOptions!(options.copyWith(vibrate: v));
                    },
                  ),
                ]),
              if (focus == null && backgroundIssue != null && !session.arrived)
                Semantics(
                  liveRegion: true,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.errorContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.notifications_off_rounded,
                          color: c.onErrorContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            backgroundIssue!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: c.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (saved != null &&
                  onLocalChange != null &&
                  onLocalRoute != null &&
                  (focus == null ||
                      focus == GuideSection.traffic ||
                      focus == GuideSection.stops ||
                      focus == GuideSection.fuel))
                RescueTools(
                  saved: saved!,
                  session: session,
                  changed: onLocalChange!,
                  applied: onLocalRoute!,
                ),
              if (session.detour case final stop? when show(GuideSection.fuel))
                section('Pause essence personnelle', [
                  line(
                    Icons.local_gas_station_rounded,
                    stop.selection.name,
                    'Retour automatique au ${stop.selection.returnLabel} · Le parcours du groupe reste inchangé.',
                  ),
                  if (onRemoveStop != null)
                    TextButton.icon(
                      onPressed: onRemoveStop,
                      icon: const Icon(Icons.undo_rounded),
                      label: const Text('Annuler la pause'),
                    ),
                ]),
              if (group || fuel)
                RideActions(
                  children: [
                    if (group)
                      RideAction(
                        onTap: onGroup!,
                        icon: Icons.groups_rounded,
                        label: 'Mon groupe',
                      ),
                    if (fuel)
                      RideAction(
                        onTap: onFuel!,
                        icon: Icons.local_gas_station_rounded,
                        label: 'Stations',
                      ),
                  ],
                ),
              if (!session.original.cycling &&
                  show(GuideSection.fuel) &&
                  saved != null)
                GuidePackDetails(saved: saved!, session: session),
              if (focus == null && !online && !session.arrived && saved == null)
                line(
                  Icons.alt_route_rounded,
                  'Retour au tracé · Désactivé',
                  'Le calcul d’une liaison demande une connexion. Le guidage sur le tracé reste disponible.',
                ),
              if (show(GuideSection.fuel) && scene.range != null)
                line(
                  Icons.local_gas_station_rounded,
                  'Autonomie estimée · ${guideDistance(scene.range!)}',
                  scene.beforeReserve! <= 0
                      ? 'Réserve estimée atteinte. Vérifiez la jauge de votre moto.'
                      : '${guideDistance(scene.beforeReserve!)} avant réserve selon votre dernière saisie, hors détours.',
                  urgent: scene.beforeReserve! <= 0,
                ),
              if (online && show(GuideSection.weather))
                section('Carte et météo', [
                  _GuideOption(
                    value: onlineMap,
                    onChanged: onMap,
                    title: const Text('Carte en relief'),
                    subtitle: Text(
                      mapUnavailable
                          ? saved != null
                                ? 'Fond en ligne indisponible. Le guidage utilise les données téléchargées dans la zone couverte.'
                                : 'Fond de carte indisponible. Le guidage continue sur le tracé local. Désactivez puis réactivez la carte pour réessayer.'
                          : 'Charge les fonds de carte de la zone traversée en ligne. Le tracé reste disponible sans réseau.',
                      style: info,
                    ),
                  ),
                  if (!session.arrived)
                    _GuideOption(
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
                  for (final h in scene.hazards.where((h) => h.weather))
                    hazard(h),
                  if (onRadar != null && !session.arrived)
                    _GuideOption(
                      value: radar,
                      onChanged: onlineMap && (!mapUnavailable || radar)
                          ? onRadar
                          : null,
                      title: const Text('Radar des précipitations'),
                      subtitle: Text(
                        !onlineMap
                            ? 'Activez la carte en relief pour voir le radar.'
                            : mapUnavailable
                            ? 'Radar indisponible sur le tracé local.'
                            : 'Dernière observation sur la carte. RainViewer reçoit les zones affichées. Le gris indique les zones hors couverture.',
                        style: info,
                      ),
                    ),
                ]),
              if (focus == null && !session.arrived && onOptions != null)
                section('Guidage', [
                  _GuideSettings(
                    options: options,
                    onOptions: onOptions!,
                    onRepeat:
                        here == null ||
                            session.checkingDirection ||
                            session.off &&
                                !session.deviated &&
                                !session.wrongWay
                        ? null
                        : onRepeat,
                    backgroundSupported: backgroundSupported,
                    hasIssue: backgroundIssue != null,
                    info: info,
                  ),
                ]),
              if (scene.hasCrew && show(GuideSection.group))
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
              if (online && !session.arrived && show(GuideSection.traffic))
                section('Trafic routier', [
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
                  if (here == null || session.off || session.checkingDirection)
                    line(
                      Icons.gps_off_rounded,
                      'Alertes du trajet en attente',
                      'Le guidage doit retrouver votre position sur le tracé.',
                    )
                  else if (scene.trafficAvailable &&
                      !scene.hazards.any((h) => !h.weather))
                    line(
                      Icons.info_outline_rounded,
                      'Aucun incident signalé',
                      'Horizon de 30 km au maximum, selon les données disponibles.',
                    ),
                  for (final h in scene.hazards.where((h) => !h.weather))
                    hazard(h),
                ]),
              if (show(GuideSection.stops) &&
                  !session.arrived &&
                  onLocalRoute != null &&
                  onLocalChange != null)
                ReturnReview(
                  session: session,
                  saved: saved,
                  online: onlineReturn,
                  changed: onLocalChange!,
                  applied: onLocalRoute!,
                ),
              if (show(GuideSection.stops))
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
                            session.remaining - session.itinerary.length + s.at,
                          ),
                        if (s.pause > 0) 'Pause de ${s.pause} min',
                      ].join(' · '),
                    ),
                  line(
                    Icons.flag_rounded,
                    'Arrivée',
                    session.arrived
                        ? 'Destination atteinte'
                        : here == null || session.checkingDirection
                        ? 'Position en attente'
                        : session.approachingStart
                        ? 'En attente du départ'
                        : session.off
                        ? 'Hors du tracé'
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
    );
  }
}

class _GuideSettings extends StatelessWidget {
  final GuideOptions options;
  final ValueChanged<GuideOptions> onOptions;
  final VoidCallback? onRepeat;
  final bool backgroundSupported;
  final bool hasIssue;
  final TextStyle info;

  const _GuideSettings({
    required this.options,
    required this.onOptions,
    required this.onRepeat,
    required this.backgroundSupported,
    required this.hasIssue,
    required this.info,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(300);
    const heading = TextStyle(fontWeight: FontWeight.w700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpansionTile(
          iconColor: c.secondary,
          collapsedIconColor: c.onPrimaryContainer,
          shape: const Border(),
          key: const PageStorageKey('guide-voice'),
          leading: compact
              ? null
              : Icon(Icons.headset_rounded, color: c.secondary),
          title: const Text('Voix et intercom', style: heading),
          subtitle: Text(
            options.alertsOnly ? 'Alertes uniquement' : 'Virages et alertes',
            style: info,
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton.tonalIcon(
                onPressed: onRepeat,
                icon: const Icon(Icons.replay_rounded),
                label: const Text('Répéter la consigne'),
              ),
            ),
            _GuideOption(
              title: const Text('Alertes uniquement'),
              subtitle: Text(
                'Les virages restent sur la carte. La voix signale les écarts et l’arrivée.',
                style: info,
              ),
              value: options.alertsOnly,
              onChanged: (v) => onOptions(options.copyWith(alertsOnly: v)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Alertes vocales', style: heading),
                  Text(
                    'Quand la voix est active, les annonces suivent la sortie audio du téléphone. Ces choix ne modifient pas les alertes sur la carte.',
                    style: info,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final sound in GuideSound.values)
                        FilterChip(
                          label: Text(switch (sound) {
                            GuideSound.danger => 'Dangers',
                            GuideSound.traffic => 'Trafic',
                            GuideSound.weather => 'Météo',
                            GuideSound.group => 'Groupe',
                            GuideSound.fuel => 'Carburant',
                            GuideSound.stop => 'Étapes',
                          }),
                          selected: options.allows(sound),
                          onSelected: (v) =>
                              onOptions(options.withSound(sound, v)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        Divider(height: 1, color: c.outline.withValues(alpha: .2)),
        ExpansionTile(
          iconColor: c.secondary,
          collapsedIconColor: c.onPrimaryContainer,
          shape: const Border(),
          key: const PageStorageKey('guide-display'),
          leading: compact
              ? null
              : Icon(Icons.phone_android_rounded, color: c.secondary),
          title: Text(
            backgroundSupported ? 'Écran et notification' : 'Écran',
            style: heading,
          ),
          subtitle: Text(
            hasIssue
                ? 'Vérifiez les réglages Android'
                : backgroundSupported && options.background
                ? 'Guidage actif même écran éteint'
                : 'Guidage au premier plan',
            style: hasIssue ? info.copyWith(color: c.error) : info,
          ),
          children: [
            if (backgroundSupported) ...[
              _GuideOption(
                title: const Text('Guidage écran éteint'),
                subtitle: Text(
                  'Le GPS reste actif et la notification permet de retrouver la carte.',
                  style: info,
                ),
                value: options.background,
                onChanged: (v) => onOptions(options.copyWith(background: v)),
              ),
              _GuideOption(
                title: const Text('Carte sur Android Auto'),
                subtitle: Text(
                  options.background
                      ? 'Ouvrez HollyBike sur l’écran connecté. Désactivez la carte pour masquer tracé, voies et positions du groupe.'
                      : 'Activez le guidage écran éteint pour retrouver la sortie sur Android Auto.',
                  style: info,
                ),
                value: options.background && options.autoMap,
                onChanged: options.background
                    ? (v) => onOptions(options.copyWith(autoMap: v))
                    : null,
              ),
              _GuideOption(
                title: const Text('Notification discrète'),
                subtitle: Text(
                  'Masquer les noms de voie et le nombre de pilotes, même téléphone déverrouillé.',
                  style: info,
                ),
                value: options.discreet,
                onChanged: (v) => onOptions(options.copyWith(discreet: v)),
              ),
            ],
            _GuideOption(
              title: const Text('Garder l’écran allumé'),
              subtitle: Text(
                'Désactivez cette option pour laisser l’écran se mettre en veille et économiser la batterie.',
                style: info,
              ),
              value: options.keepAwake,
              onChanged: (v) => onOptions(options.copyWith(keepAwake: v)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Keep the entire explanation available even when a large text size leaves
/// little space alongside the switch. The whole row toggles the setting.
class _GuideOption extends StatelessWidget {
  const _GuideOption({
    required this.title,
    required this.subtitle,
    required this.onChanged,
    required this.value,
  });
  final Widget title, subtitle;
  final ValueChanged<bool>? onChanged;
  final bool value;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final change = onChanged;
    return MergeSemantics(
      child: InkWell(
        onTap: change == null ? null : () => change(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 5, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: DefaultTextStyle(
                      style: theme.textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w700,
                        color: change == null
                            ? c.onPrimaryContainer
                            : c.onPrimary,
                      ),
                      child: title,
                    ),
                  ),
                  Switch(value: value, onChanged: change),
                ],
              ),
              DefaultTextStyle(
                style: theme.textTheme.bodySmall!.copyWith(
                  fontSize: 13,
                  height: 1.4,
                  color: c.onPrimaryContainer,
                ),
                child: subtitle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
