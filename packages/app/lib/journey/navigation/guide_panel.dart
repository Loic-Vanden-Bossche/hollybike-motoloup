import 'package:material_ui/material_ui.dart';

import 'guide_canvas.dart';
import 'guide_route.dart';
import 'guide_session.dart';

String guideDistance(double meters) {
  if (meters >= 1000) {
    return '${(meters / 1000).toStringAsFixed(meters >= 10000 ? 0 : 1).replaceFirst('.', ',')} km';
  }
  if (meters < 10) return '< 10 m';
  return '${(meters / 10).round() * 10} m';
}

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
    final locked = fresh && session.moving;
    final next = session.next;
    final lost = !valid || session.off;
    final back = session.connector != null;
    final done = valid && session.arrived;
    final bg = day ? const Color(0xfff8fbf8) : const Color(0xff061117);
    final ink = day ? const Color(0xff03171e) : Colors.white;
    final panel = day ? const Color(0xffe6efee) : const Color(0xff112931);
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              fit(
                back
                    ? 'LIAISON'
                    : onRecalculate == null
                    ? 'HORS CONNEXION'
                    : 'GUIDAGE GPS',
                12,
                focus,
              ),
              Text(
                title,
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
    final direction = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        color: panel,
        border: Border.all(color: focus.withValues(alpha: .45)),
        gradient: LinearGradient(
          colors: [
            Color.alphaBlend(focus.withValues(alpha: .13), panel),
            panel,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 15, 16, 16),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: AnimatedSwitcher(
                duration: duration,
                child: FittedBox(
                  key: ValueKey(glyph),
                  child: Icon(glyph, size: 94, color: focus),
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
                  fit(main, 48, ink, weight: FontWeight.w900),
                  fit(action, 22, focus),
                  const SizedBox(height: 5),
                  Text(
                    note,
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final speed = session.fix?.speed;
    final stats = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: fit(
                valid && speed != null && speed >= 0 && speed <= 100
                    ? '${(speed * 3.6).round()} km/h'
                    : '– km/h',
                29,
                ink,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: fit(
                  lost
                      ? '– km restants'
                      : '${guideDistance(done ? 0 : session.remaining)} restants',
                  20,
                  ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: done ? 1 : (session.at / session.current.length).clamp(0, 1),
          color: focus,
          backgroundColor: ink.withValues(alpha: .16),
          minHeight: 6,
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
            padding: const EdgeInsets.symmetric(horizontal: 10),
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
      spacing: 10,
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
      ],
    );
    final drawing = Column(
      children: [
        ?banner,
        Expanded(
          child: GuideCanvas(session: session, day: day, valid: valid),
        ),
      ],
    );
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide =
                box.maxWidth >= 560 && box.maxWidth > box.maxHeight * 1.28;
            final column = Padding(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 10 : 16,
                vertical: 10,
              ),
              child: Column(
                children: [
                  header,
                  const SizedBox(height: 12),
                  Expanded(
                    flex: wide ? 5 : 3,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: wide
                            ? box.maxWidth * .52 - 20
                            : box.maxWidth - 32,
                        child: direction,
                      ),
                    ),
                  ),
                  if (!wide) Expanded(flex: 5, child: drawing),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: wide ? 46 : 62,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: wide
                            ? box.maxWidth * .52 - 20
                            : box.maxWidth - 32,
                        child: stats,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  controls,
                ],
              ),
            );
            if (!wide) return column;
            return Row(
              children: [
                Expanded(flex: 52, child: column),
                Expanded(flex: 48, child: drawing),
              ],
            );
          },
        ),
      ),
    );
  }
}
