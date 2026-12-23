import 'package:material_ui/material_ui.dart';

import 'guide_canvas.dart';
import 'guide_map.dart';
import 'guide_scene.dart';
import 'guide_route.dart';
import 'guide_session.dart';

export 'guide_scene.dart' show guideDistance;

IconData _icon(Direction direction) => switch (direction) {
  Direction.straight => Icons.straight_rounded,
  Direction.left => Icons.turn_left_rounded,
  Direction.right => Icons.turn_right_rounded,
  Direction.bearLeft => Icons.turn_slight_left_rounded,
  Direction.bearRight => Icons.turn_slight_right_rounded,
  Direction.sharpLeft => Icons.turn_sharp_left_rounded,
  Direction.sharpRight => Icons.turn_sharp_right_rounded,
  Direction.circle => Icons.roundabout_right_rounded,
  Direction.finish => Icons.flag_rounded,
  Direction.merge => Icons.merge_rounded,
};

class GuidePanel extends StatelessWidget {
  final String title;
  final Widget? banner;
  final GuideScene scene;
  final bool onlineMap, online;
  final VoidCallback? onDetails;
  final GuideSession session;
  final int now;
  final String? issue;
  final bool day, voice, preparing, recalculate;
  final VoidCallback onVoice, onSun, retry;
  final VoidCallback? onRecalculate;
  const GuidePanel({
    super.key,
    required this.title,
    this.banner,
    this.scene = const GuideScene(),
    this.onlineMap = false,
    this.online = false,
    this.onDetails,
    required this.session,
    required this.now,
    required this.day,
    required this.voice,
    required this.preparing,
    required this.recalculate,
    required this.onVoice,
    required this.onSun,
    required this.onRecalculate,
    required this.retry,
    this.issue,
  });

  @override
  Widget build(BuildContext context) {
    final fresh = issue == null && session.fresh(now);
    final valid = fresh && !session.checkingDirection;
    final locked = session.moving;
    final next = session.next;
    final lost = !valid || session.off;
    final back = session.connector != null;
    final done = valid && session.arrived;
    final bg = day ? const Color(0xffeff5f4) : const Color(0xff061117);
    final ink = day ? const Color(0xff03171e) : Colors.white;
    final panel = day ? Colors.white : const Color(0xff112931);
    final accent = day ? const Color(0xff005c4c) : const Color(0xff61f4d0);
    final copper = day ? const Color(0xff9f3200) : const Color(0xffffa361);
    final focus = lost || back ? copper : accent;
    final glyph = !valid
        ? Icons.gps_off_rounded
        : session.off
        ? Icons.wrong_location_rounded
        : done
        ? Icons.flag_rounded
        : _icon(next.direction);
    final main = !valid
        ? 'GPS'
        : session.off
        ? guideDistance(session.gap)
        : done
        ? 'Arrivé'
        : guideDistance(session.until);
    final action = !valid
        ? issue ?? (fresh ? 'Vérification du cap' : 'Recherche du GPS')
        : session.wrongWay
        ? 'Sens opposé'
        : session.off
        ? (session.pending != null
              ? 'Calcul de la liaison'
              : session.deviated
              ? 'Hors du tracé'
              : 'Écart détecté')
        : done
        ? 'Fin du guidage'
        : next.label;
    final note = !valid
        ? 'Consignes en attente'
        : session.off
        ? (session.failed
              ? 'Liaison indisponible'
              : session.pending != null
              ? 'Vers le parcours initial'
              : 'Distance au tracé')
        : done
        ? title
        : next.road.isNotEmpty
        ? next.road
        : next.estimated
        ? 'D’après le tracé GPS'
        : back
        ? 'Sur la liaison'
        : 'Sur le parcours';
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 220);
    Widget fit(
      String label,
      double size,
      Color color, {
      FontWeight weight = FontWeight.w800,
    }) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: weight,
          height: 1.13,
          letterSpacing: size > 24 ? -.8 : 0,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    Widget control(
      IconData icon,
      String name,
      VoidCallback? onTap, {
      bool enabled = false,
    }) => IconButton(
      tooltip: name,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        backgroundColor: enabled ? accent : panel,
        foregroundColor: enabled ? bg : ink,
        disabledForegroundColor: ink.withValues(alpha: .5),
      ),
      onPressed: onTap,
      icon: Icon(icon),
    );
    final header = Row(
      spacing: 10,
      children: [
        control(
          Icons.arrow_back_rounded,
          'Quitter le guidage',
          () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: fit(
                  back
                      ? 'LIAISON'
                      : onRecalculate == null
                      ? 'HORS CONNEXION'
                      : 'GUIDAGE GPS',
                  12,
                  focus,
                ),
              ),
              Flexible(
                child: Text(
                  title,
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        control(
          day ? Icons.dark_mode_rounded : Icons.wb_sunny_rounded,
          day ? 'Mode nuit' : 'Plein soleil',
          locked ? null : onSun,
        ),
      ],
    );
    final turnColor = lost || back
        ? (day ? const Color(0xff843509) : const Color(0xff522b1f))
        : day
        ? const Color(0xff005c51)
        : const Color(0xff113e3d);
    final turnInk = lost || back
        ? const Color(0xffffd4a9)
        : const Color(0xff99f9df);
    final following = session.following;
    final after =
        valid &&
            !session.off &&
            !done &&
            session.until < 500 &&
            following != null &&
            following.at - next.at < 180
        ? following
        : null;
    final turnStyle = BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          turnColor,
          Color.alphaBlend(Colors.black.withValues(alpha: .19), turnColor),
        ],
      ),
    );
    final direction = Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 16, 10),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: AnimatedSwitcher(
              duration: duration,
              child: FittedBox(
                key: ValueKey(glyph),
                child: Icon(glyph, size: 88, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 7,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: fit(
                        main,
                        48,
                        Colors.white,
                        weight: FontWeight.w900,
                      ),
                    ),
                    if (after != null) ...[
                      const SizedBox(width: 4),
                      Column(
                        children: [
                          Text(
                            'PUIS',
                            style: TextStyle(
                              color: turnInk,
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                            ),
                          ),
                          Icon(
                            _icon(after.direction),
                            size: 26,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                fit(action, 22, turnInk),
                const SizedBox(height: 5),
                Text(
                  note,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    height: 1.25,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final speed = session.fix?.speed;
    Widget metric(String caption, String value, Color color, Alignment align) =>
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: align,
                child: fit(caption, 11, ink.withValues(alpha: .75)),
              ),
              Align(
                alignment: align,
                child: fit(value, 25, color, weight: FontWeight.w900),
              ),
            ],
          ),
        );
    final stats = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          spacing: 6,
          children: [
            metric(
              'VITESSE',
              valid && speed != null && speed >= 0 && speed <= 100
                  ? '${(speed * 3.6).round()} km/h'
                  : '– km/h',
              ink,
              Alignment.centerLeft,
            ),
            metric(
              'RESTANT',
              lost ? '– km' : guideDistance(done ? 0 : session.remaining),
              ink,
              Alignment.center,
            ),
            metric(
              'ARRIVÉE EST.',
              scene.eta == null || lost ? '– – : – –' : guideClock(scene.eta!),
              focus,
              Alignment.centerRight,
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: done ? 1 : (session.at / session.current.length).clamp(0, 1),
          color: focus,
          backgroundColor: ink.withValues(alpha: .14),
          minHeight: 5,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
    Widget button(
      IconData icon,
      String label,
      VoidCallback? onPressed,
      bool selected,
    ) => Expanded(
      child: Semantics(
        selected: selected,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 50),
            padding: const EdgeInsets.symmetric(horizontal: 7),
            backgroundColor: selected ? accent : panel,
            foregroundColor: selected ? bg : ink,
            disabledForegroundColor: ink.withValues(alpha: .62),
            disabledBackgroundColor: panel,
          ),
          icon: Icon(icon, size: 22),
          onPressed: onPressed,
          label: FittedBox(
            child: Text(
              label,
              maxLines: 1,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ),
    );
    final controls = Row(
      spacing: 6,
      children: [
        button(
          voice ? Icons.volume_up_rounded : Icons.volume_off_rounded,
          preparing
              ? 'Voix…'
              : voice
              ? 'Voix active'
              : 'Activer la voix',
          preparing ? null : onVoice,
          voice,
        ),
        if (issue != null)
          button(Icons.refresh, 'Réessayer', retry, false)
        else if (onRecalculate != null)
          button(
            Icons.alt_route_rounded,
            recalculate ? 'Liaison auto' : 'Recalcul',
            locked ? null : onRecalculate,
            recalculate,
          ),
        if (onDetails != null)
          button(
            Icons.tune_rounded,
            'Trajet',
            locked ? null : onDetails,
            false,
          ),
      ],
    );
    final fallback = GuideCanvas(
      session: session,
      day: day,
      valid: valid,
      pins: scene.pins,
    );
    final map = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: onlineMap
          ? GuideMap(
              session: session,
              day: day,
              valid: valid,
              pins: scene.pins,
              fallback: fallback,
            )
          : fallback,
    );
    final alert = scene.alerts.firstOrNull;
    final strip = _RideStrip(
      scene: scene,
      online: online,
      panel: panel,
      accent: accent,
      ink: ink,
      onTap: locked ? null : onDetails,
    );
    final showStrip = online || scene.hasCrew;
    final warning = alert == null
        ? null
        : _Warning(
            alert: alert,
            day: day,
            more: scene.alerts.length - 1,
            onTap: locked ? null : onDetails,
          );

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide =
                box.maxWidth >= 500 && box.maxWidth > box.maxHeight * 1.28;
            final slim = box.maxHeight < 660;
            final pad = wide || slim ? 9.0 : 14.0;
            final gap = SizedBox(height: slim ? 6 : 10);
            final width = (wide ? box.maxWidth * .5 : box.maxWidth) - pad * 2;
            Widget sized(Widget child) => FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: width, child: child),
            );
            final instruction = DecoratedBox(
              decoration: turnStyle,
              child: SizedBox(width: width, child: sized(direction)),
            );
            final drawing = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?banner,
                Expanded(child: map),
                if (warning != null) ...[gap, warning],
                if (showStrip) ...[gap, strip],
              ],
            );
            final left = Padding(
              padding: EdgeInsets.symmetric(
                horizontal: pad,
                vertical: slim ? 5 : 10,
              ),
              child: Column(
                children: [
                  SizedBox(height: 48, child: header),
                  gap,
                  if (wide)
                    Expanded(child: instruction)
                  else ...[
                    SizedBox(
                      height: (box.maxHeight * .18).clamp(93, 142),
                      child: instruction,
                    ),
                    gap,
                    Expanded(child: drawing),
                  ],
                  gap,
                  SizedBox(height: wide && slim ? 46 : 54, child: sized(stats)),
                  gap,
                  SizedBox(height: 50, child: controls),
                ],
              ),
            );
            if (!wide) return left;
            return Row(
              children: [
                Expanded(child: left),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 10, 8),
                    child: drawing,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  final GuideAlert alert;
  final int more;
  final bool day;
  final VoidCallback? onTap;
  const _Warning({
    required this.alert,
    required this.more,
    required this.day,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = alert.urgent
        ? const Color(0xff301807)
        : day
        ? const Color(0xff133c3a)
        : const Color(0xffb3f6e8);
    final bg = alert.urgent
        ? const Color(0xffffb36f)
        : day
        ? const Color(0xffdaeeea)
        : const Color(0xff12373c);
    return Semantics(
      liveRegion: alert.urgent,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                spacing: 10,
                children: [
                  Icon(alert.icon, size: 25, color: color),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alert.title,
                            style: TextStyle(
                              fontSize: 17,
                              color: color,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (alert.detail.isNotEmpty)
                            Text(
                              alert.detail.characters.take(28).toString(),
                              style: TextStyle(
                                fontSize: 13,
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (alert.distance != null || more > 0)
                    SizedBox(
                      width: 74,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          alert.distance != null
                              ? (alert.distance! < 30
                                    ? 'Ici'
                                    : guideDistance(alert.distance!))
                              : '+$more',
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RideStrip extends StatelessWidget {
  final GuideScene scene;
  final bool online;
  final Color ink, panel, accent;
  final VoidCallback? onTap;
  const _RideStrip({
    required this.scene,
    required this.online,
    required this.ink,
    required this.panel,
    required this.accent,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final count = scene.riders.length;
    final traffic = scene.hazards.where((h) => !h.weather).length;
    final weather = scene.weather;
    Widget item(IconData icon, String label, {bool muted = false}) => Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Icon(
              icon,
              size: 20,
              color: muted ? ink.withValues(alpha: .62) : accent,
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
    final divider = Container(
      width: 1,
      height: 20,
      color: ink.withValues(alpha: .15),
    );
    return Material(
      borderRadius: BorderRadius.circular(16),
      color: panel,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              spacing: 8,
              children: [
                if (scene.hasCrew)
                  item(
                    Icons.groups_rounded,
                    scene.connected
                        ? '$count pilote${count > 1 ? 's' : ''}'
                        : 'Hors ligne',
                    muted: !scene.connected,
                  ),
                if (scene.hasCrew && online) divider,
                if (online) ...[
                  item(
                    switch (weather?.code) {
                      0 || 1 => Icons.wb_sunny_rounded,
                      95 || 96 || 99 => Icons.thunderstorm_rounded,
                      61 ||
                      63 ||
                      65 ||
                      80 ||
                      81 ||
                      82 => Icons.water_drop_rounded,
                      71 || 73 || 75 || 77 || 85 || 86 => Icons.ac_unit_rounded,
                      _ => Icons.cloud_outlined,
                    },
                    !scene.weatherEnabled
                        ? 'Météo +'
                        : weather?.temperature != null
                        ? '${weather!.temperature!.round()} °C'
                        : weather?.summary ??
                              (scene.loading ? 'Météo…' : 'Météo —'),
                    muted: weather == null,
                  ),
                  divider,
                  item(
                    Icons.traffic_rounded,
                    scene.trafficAvailable
                        ? 'Trafic · $traffic'
                        : scene.loading
                        ? 'Trafic…'
                        : 'Trafic —',
                    muted: !scene.trafficAvailable,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
