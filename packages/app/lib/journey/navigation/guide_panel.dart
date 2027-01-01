import 'package:hollybike/offline/guide_pack.dart';
import 'package:hollybike/theme/club_finish.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'guide_audio.dart';
import 'guide_canvas.dart';
import 'guide_colors.dart';
import 'guide_details.dart';
import 'guide_icon.dart';
import 'guide_map.dart';
import 'guide_scene.dart';
import 'guide_session.dart';

export 'guide_scene.dart' show guideDistance;

class GuidePanel extends StatelessWidget {
  final bool cycleSport;
  final GuidePack? saved;
  final String title;
  final Widget? banner;
  final GuideScene scene;
  final bool onlineMap, online, radar;
  final bool mapUnavailable;
  final ValueChanged<bool>? onMapUnavailable;
  final VoidCallback? onDetails, onArrival;
  final ValueChanged<GuideSection>? onSection;
  final GuideSession session;
  final int now;
  final String? issue;
  final bool day, voice, preparing, recalculate;
  final VoidCallback onVoice, onSun, retry;
  final VoidCallback? onRecalculate;
  const GuidePanel({
    super.key,
    this.cycleSport = false,
    this.saved,
    required this.title,
    this.banner,
    this.scene = const GuideScene(),
    this.onlineMap = false,
    this.radar = false,
    this.mapUnavailable = false,
    this.onMapUnavailable,
    this.online = false,
    this.onDetails,
    this.onSection,
    this.onArrival,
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
    final approaching = fresh && session.approachingStart;
    final done = session.arrived;
    final valid = done || fresh && !session.checkingDirection;
    final locked = session.controlsLocked(now);
    final next = session.next;
    final lost = !valid || session.off;
    final back = session.connector != null;
    final scheme = Theme.of(context).colorScheme;
    final colors = scheme.isClub ? scheme : null;
    final bg =
        colors?.primary ??
        (day ? const Color(0xffeff5f4) : const Color(0xff061117));
    final ink =
        colors?.onPrimary ?? (day ? const Color(0xff03171e) : Colors.white);
    final panel =
        colors?.primaryContainer ??
        (day ? Colors.white : const Color(0xff112931));
    final accent =
        colors?.secondary ??
        (day ? const Color(0xff005c4c) : const Color(0xff61f4d0));
    final selectedFill = colors?.copper ?? accent;
    final selectedInk = colors?.onCopper ?? bg;
    // The club background and the dock can be nearly identical in daylight.
    final controlBorder = colors == null
        ? null
        : BorderSide(color: Color.lerp(panel, accent, .77)!);
    final copper =
        colors?.copper ??
        (day ? const Color(0xff9f3200) : const Color(0xffffa361));
    final focus = lost || back ? copper : accent;
    final glyph = !valid
        ? Icons.gps_off_rounded
        : approaching
        ? Icons.my_location_rounded
        : session.off
        ? Icons.wrong_location_rounded
        : done
        ? Icons.flag_rounded
        : guideIcon(next.direction);
    final main = !fresh && !done
        ? 'GPS'
        : session.checkingDirection || session.wrongWay
        ? 'Cap'
        : approaching
        ? '${session.startDistance.round()} m'
        : session.off
        ? guideDistance(session.gap)
        : done
        ? 'Arrivé'
        : guideDistance(session.until);
    final action = !valid
        ? issue ?? (fresh ? 'Vérification du cap' : 'Recherche du GPS')
        : session.wrongWay
        ? 'Sens opposé'
        : approaching
        ? 'Rejoindre le départ'
        : session.off
        ? (session.uncertainGps
              ? 'Position à confirmer'
              : session.pending != null
              ? 'Calcul de la liaison'
              : session.deviated
              ? 'Hors du tracé'
              : 'Écart détecté')
        : done
        ? 'Fin du guidage'
        : next.label;
    final note = !valid
        ? 'Consignes en attente'
        : approaching
        ? 'Distance à vol d’oiseau'
        : session.off
        ? (session.failed
              ? session.outsideNetwork
                    ? 'Hors zone de calcul'
                    : 'Liaison indisponible'
              : session.pending != null
              ? 'Vers le parcours initial'
              : session.wrongWay
              ? 'Vérifiez le sens du parcours'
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
    final speed = session.fix?.speed;
    final speedText = fresh && speed != null && speed >= 0 && speed <= 100
        ? '${(speed * 3.6).round()}'
        : '–';
    // Keep the club palette even off route. Inverting the symbol also
    // distinguishes a warning when the club uses just one color.
    final warningSign =
        lost || back || session.uncertainGps || session.wrongWay;
    final turnColor = colors != null
        ? (warningSign ? colors.copper : colors.secondary)
        : lost || back
        ? (day ? const Color(0xff8e3c0e) : const Color(0xff582819))
        : day
        ? const Color(0xff006857)
        : const Color(0xff144b47);
    final signInk = colors == null
        ? Colors.white
        : warningSign
        ? colors.onCopper
        : colors.onSecondary;
    final turnInk = colors != null
        ? signInk
        : lost || back
        ? const Color(0xffffd4a9)
        : const Color(0xffa4ffe2);
    final invertIcon = colors != null && warningSign;
    final following = session.following;
    final after =
        !lost &&
            !done &&
            session.until < 500 &&
            following != null &&
            following.at - next.at < 180
        ? following
        : null;
    final accuracy = session.fix?.accuracy.ceil() ?? 0;
    final cycleInfo =
        session.original.cycling &&
            fresh &&
            !done &&
            !approaching &&
            !session.off &&
            !session.uncertainGps &&
            !session.wrongWay
        ? cycleReadout(session, cycleSport)
        : null;
    final status = fresh && !done && !approaching && session.uncertainGps
        ? accuracy == 0
              ? 'GPS IMPRÉCIS'
              : 'GPS ± $accuracy m'
        : back
        ? 'LIAISON'
        : session.detour != null && !done && !session.off
        ? session.at < session.detour!.pump
              ? 'PAUSE ESSENCE'
              : 'RETOUR · ${session.detour!.selection.returnLabel.toUpperCase()}'
        : saved != null && (!onlineMap || mapUnavailable)
        ? saved!.status(session, now)
        : !online && onRecalculate == null
        ? 'HORS CONNEXION'
        : online && (mapUnavailable || !onlineMap)
        ? 'TRACÉ LOCAL'
        : null;
    final statusOnSign =
        status != null && (banner != null || scene.alerts.isNotEmpty);
    final roadBadge =
        !lost &&
        !done &&
        next.road.isNotEmpty &&
        next.road.length <= 8 &&
        status == null;
    final shade = colors == null
        ? const Color(0xff021c20)
        : day
        ? colors.onPrimary
        : colors.surface;
    final shadow = [
      BoxShadow(
        color: shade.withValues(alpha: .15),
        blurRadius: 16,
        offset: const Offset(0, 5),
      ),
      BoxShadow(
        color: shade.withValues(alpha: .09),
        blurRadius: 3,
        offset: const Offset(0, 1),
      ),
    ];
    Widget floating(Widget child, double radius, {Color? color}) {
      final corners = BorderRadius.circular(radius);
      return Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: corners,
          boxShadow: shadow,
        ),
        foregroundDecoration: colors == null
            ? null
            : BoxDecoration(
                borderRadius: corners,
                border: Border.all(color: accent.withValues(alpha: .28)),
              ),
        child: child,
      );
    }

    // Keep the distance and action in the same place as street names change.
    Widget direction(bool dense) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: shadow,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            turnColor,
            colors == null
                ? Color.alphaBlend(const Color(0x43001620), turnColor)
                : Color.lerp(turnColor, ink, .14)!,
          ],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 9 : 12,
          vertical: dense ? 5 : 9,
        ),
        child: Row(
          children: [
            SizedBox(
              width: dense ? 48 : (after != null ? 58 : 78),
              child: AnimatedSwitcher(
                duration: duration,
                child: FittedBox(
                  key: ValueKey((glyph, invertIcon)),
                  child: invertIcon
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            color: signInk,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Icon(glyph, size: 58, color: turnColor),
                          ),
                        )
                      : Icon(glyph, size: 78, color: signInk),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 9,
                    child: Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          flex: 6,
                          child: fit(
                            main,
                            42,
                            signInk,
                            weight: FontWeight.w900,
                          ),
                        ),
                        if (roadBadge || statusOnSign)
                          Flexible(
                            flex: statusOnSign ? 5 : 4,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth: statusOnSign ? 90 : 66,
                                maxHeight: 28,
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 7,
                              ),
                              decoration: BoxDecoration(
                                color: colors == null
                                    ? signInk.withValues(alpha: .14)
                                    : signInk,
                                border: Border.all(
                                  color: signInk.withValues(alpha: .31),
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: fit(
                                statusOnSign ? status : note,
                                statusOnSign ? 11 : 15,
                                colors == null ? signInk : turnColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(flex: 5, child: fit(action, 21, turnInk)),
                  if (!roadBadge)
                    Expanded(
                      flex: 4,
                      child: fit(note, 15, signInk, weight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            if (after != null) ...[
              const SizedBox(width: 8),
              Container(
                width: 1,
                height: 44,
                color: signInk.withValues(alpha: .25),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: dense ? 32 : 40,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      fit('PUIS', 11, turnInk),
                      const SizedBox(height: 4),
                      Icon(
                        guideIcon(after.direction),
                        size: 32,
                        color: signInk,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    Widget metric(String caption, String value, Color color) => Expanded(
      child: Column(
        children: [
          Expanded(
            flex: 3,
            child: Center(
              child: fit(value, 24, color, weight: FontWeight.w900),
            ),
          ),
          Expanded(
            flex: 2,
            child: Center(child: fit(caption, 11, ink.withValues(alpha: .74))),
          ),
        ],
      ),
    );

    Widget control(IconData icon, String name, VoidCallback? onTap) =>
        IconButton(
          tooltip: name,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            foregroundColor: ink,
            disabledForegroundColor: ink.withValues(alpha: .5),
          ),
          onPressed: onTap,
          icon: Icon(icon),
        );

    Widget button(
      IconData icon,
      String label,
      VoidCallback? onPressed,
      bool selected, {
      String? tooltip,
      String? state,
    }) => Expanded(
      flex: state != null || label.length > 7 ? 5 : 4,
      child: Tooltip(
        message: tooltip ?? label,
        child: Semantics(
          selected: selected,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              backgroundColor: selected ? selectedFill : bg,
              foregroundColor: selected ? selectedInk : ink,
              side: selected ? null : controlBorder,
              disabledForegroundColor: ink.withValues(alpha: .65),
              disabledBackgroundColor: bg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: onPressed,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.28,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: !selected && onPressed != null
                        ? colors?.secondary
                        : null,
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (state != null)
                            Text(
                              state,
                              style: TextStyle(
                                color: selected
                                    ? selectedInk
                                    : ink.withValues(alpha: .75),
                                fontSize: 11,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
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

    final voiceIcon = voice
        ? Icons.volume_up_rounded
        : Icons.volume_off_rounded;
    final voiceLabel = preparing
        ? 'Voix…'
        : voice
        ? 'Voix active'
        : 'Activer la voix';
    final compactControls = done || locked;
    Widget instruments(bool dense) => floating(
      Padding(
        padding: dense
            ? const EdgeInsets.all(4)
            : const EdgeInsets.fromLTRB(8, 8, 8, 7),
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  control(
                    Icons.close_rounded,
                    'Quitter le guidage',
                    () => Navigator.of(context).maybePop(),
                  ),
                  if (done && onArrival != null)
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: selectedFill,
                          foregroundColor: selectedInk,
                          // Guidance has its own day/night switch and ink pair.
                          backgroundBuilder:
                              Theme.of(context).extension<ClubFinish>() == null
                              ? null
                              : (_, _, child) => child!,
                        ),
                        onPressed: onArrival,
                        icon: const Icon(Icons.event_rounded),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Ouvrir la sortie'),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: Row(
                              spacing: 5,
                              children: [
                                metric(
                                  approaching ? 'PARCOURS' : 'RESTANT',
                                  approaching
                                      ? guideDistance(session.itinerary.length)
                                      : lost
                                      ? '– km'
                                      : done
                                      ? '0 km'
                                      : guideDistance(session.remaining),
                                  ink,
                                ),
                                Container(
                                  width: 1,
                                  height: 25,
                                  color: ink.withValues(alpha: .13),
                                ),
                                metric(
                                  approaching
                                      ? 'PRÉCISION GPS'
                                      : scene.eta == null ||
                                            lost ||
                                            session.returnDeadline == null
                                      ? 'ARRIVÉE EST.'
                                      : 'MARGE ${session.spareMinutes(scene.eta!)} MIN',
                                  approaching
                                      ? accuracy > 0
                                            ? '± $accuracy m'
                                            : '–'
                                      : scene.eta == null || lost
                                      ? '– – : – –'
                                      : guideClock(scene.eta!),
                                  focus,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 3),
                          LinearProgressIndicator(
                            value: done
                                ? 1
                                : (session.at / session.current.length).clamp(
                                    0,
                                    1,
                                  ),
                            color: focus,
                            backgroundColor: ink.withValues(
                              alpha: colors?.brightness == Brightness.dark
                                  ? .10
                                  : .14,
                            ),
                            minHeight: 4,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                    ),
                  if (done)
                    const SizedBox(width: 48)
                  else if (compactControls)
                    IconButton(
                      tooltip: voice ? 'Désactiver la voix' : voiceLabel,
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                        backgroundColor: voice ? selectedFill : bg,
                        foregroundColor: voice ? selectedInk : ink,
                        side: voice ? null : controlBorder,
                      ),
                      onPressed: preparing ? null : onVoice,
                      icon: Icon(voiceIcon),
                    )
                  else
                    control(
                      day ? Icons.dark_mode_rounded : Icons.wb_sunny_rounded,
                      day ? 'Mode nuit' : 'Plein soleil',
                      locked ? null : onSun,
                    ),
                ],
              ),
            ),
            if (!compactControls) ...[
              SizedBox(height: dense ? 4 : 8),
              Row(
                spacing: 6,
                children: [
                  button(
                    voiceIcon,
                    preparing ? 'Voix…' : 'Voix',
                    preparing ? null : onVoice,
                    voice,
                    tooltip: voice ? 'Désactiver la voix' : voiceLabel,
                  ),
                  if (issue != null)
                    button(Icons.refresh, 'Réessayer', retry, false)
                  else if (onRecalculate != null && !done)
                    button(
                      Icons.alt_route_rounded,
                      'Recalcul',
                      locked ? null : onRecalculate,
                      recalculate,
                      tooltip: 'Retour au tracé',
                      state: recalculate ? 'Auto' : 'Désactivé',
                    ),
                  if (onDetails != null)
                    button(
                      Icons.tune_rounded,
                      'Trajet',
                      locked ? null : onDetails,
                      false,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      24,
      color: panel,
    );
    // Keep an urgent warning visible even while confirming a rider action.
    final urgent = banner == null
        ? null
        : scene.alerts.where((alert) => alert.urgent).firstOrNull;
    final alert = urgent ?? scene.alerts.firstOrNull;
    final feedback = urgent == null ? banner : null;
    final showStrip = !done && (online || scene.hasCrew);
    VoidCallback? shortcut(GuideSection section) {
      if (locked) return null;
      return onSection == null ? onDetails : () => onSection!(section);
    }

    final strip = _RideStrip(
      scene: scene,
      online: online,
      panel: panel,
      accent: accent,
      ink: ink,
      shortcut: shortcut,
    );
    final warning =
        feedback ??
        (alert == null
            ? null
            : _Warning(
                alert: alert,
                day: day,
                more: scene.alerts.length - 1,
                onTap: shortcut(switch (alert.sound) {
                  GuideSound.group => GuideSection.group,
                  GuideSound.weather => GuideSection.weather,
                  GuideSound.fuel =>
                    scene.range != null && alert.id.startsWith('fuel-')
                        ? GuideSection.fuel
                        : GuideSection.stops,
                  GuideSound.stop => GuideSection.stops,
                  GuideSound.traffic ||
                  GuideSound.danger => GuideSection.traffic,
                }),
              ));

    return Scaffold(
      backgroundColor: bg,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final safe = MediaQuery.paddingOf(context);
          final size = constraints.biggest;
          final room = safe.deflateRect(Offset.zero & size);
          final wide = room.width >= 444 && room.width > room.height * 1.18;
          final compact = wide || room.height < 670;
          // Keep the 48 dp controls at their native size. In short landscape
          // windows the conditions strip fits below the map, beside the dock.
          final dense = room.height < (wide ? 350 : 494);
          final (
            margin,
            gap,
            preferredSign,
            speedSize,
            fullDock,
            smallDock,
          ) = dense
              ? (4.0, 4.0, 76.0, 56.0, 108.0, 56.0)
              : compact
              ? (8.0, 6.0, 86.0, 60.0, 120.0, 64.0)
              : (14.0, 10.0, 102.0, 70.0, 124.0, 68.0);
          final width = wide
              ? (room.width * .46)
                    .clamp(304.0, 374.0)
                    .clamp(0.0, room.width - 188)
              : (room.width - margin * 2).clamp(0.0, 490.0);
          final dockHeight = compactControls ? smallDock : fullDock;
          final bottomHeight = speedSize + gap + dockHeight;
          final available =
              room.height - 2 * margin - (wide ? gap : 120 + gap * 2);
          // Budget for the parked dock even while moving. The map and
          // conditions must not jump to the other side at every stop.
          final headroom = available - speedSize - gap - fullDock;
          final sideStrip =
              wide && showStrip && preferredSign + gap + 48 > headroom;
          final signHeight =
              (headroom - (showStrip && !sideStrip ? gap + 48 : 0)).clamp(
                64.0,
                preferredSign,
              );
          final topHeight =
              signHeight + (showStrip && !sideStrip ? gap + 48 : 0);
          final scale = (available / (topHeight + bottomHeight)).clamp(
            0.0,
            1.0,
          );
          final x = wide
              ? room.left + margin
              : room.center.dx - width * scale / 2;
          final insets = wide
              ? EdgeInsets.fromLTRB(
                  x + width * scale + gap,
                  room.top,
                  safe.right,
                  safe.bottom + (sideStrip ? margin + 48 + gap : 0),
                )
              : EdgeInsets.fromLTRB(
                  safe.left,
                  room.top + margin + topHeight * scale + gap,
                  safe.right,
                  safe.bottom + margin + bottomHeight * scale + gap,
                );
          // A marker spans about 32 pixels. Scale the grouping radius with
          // the clear viewport, capped so distant riders stay separate.
          final height = insets.deflateRect(Offset.zero & size).height;
          final markers = locked && height > 0
              ? scene.movingPins(
                  (32 * session.camera(valid: valid).range / (height * .68))
                      .clamp(0.0, 60.0),
                  banner: feedback == null ? alert?.title : null,
                )
              : scene.pins;
          final pins = saved == null || onlineMap && !mapUnavailable
              ? markers
              : [...markers, ...saved!.pins(session, valid: valid && fresh)];
          final fallback = GuideCanvas(
            clubColors: colors,
            session: session,
            day: day,
            valid: valid && fresh,
            insets: insets,
            pins: pins,
          );

          Widget place({
            required Widget child,
            required double height,
            bool top = false,
          }) => Positioned(
            left: x,
            width: width * scale,
            height: height * scale,
            top: top ? room.top + margin : null,
            bottom: top ? null : safe.bottom + margin,
            child: FittedBox(
              child: SizedBox(width: width, height: height, child: child),
            ),
          );

          // Only the camera is inset. Keep a single edge-to-edge map alive
          // when a warning arrives or the device rotates.
          return Stack(
            fit: StackFit.expand,
            children: [
              if (onlineMap || saved != null)
                GuideMap(
                  clubColors: colors,
                  saved: saved,
                  online: onlineMap,
                  session: session,
                  radar: radar,
                  day: day,
                  valid: valid && fresh,
                  insets: insets,
                  pins: pins,
                  fallback: fallback,
                  onMapUnavailable: onMapUnavailable,
                )
              else
                fallback,
              RepaintBoundary(
                key: const ValueKey('guide-overlay'),
                child: Stack(
                  children: [
                    if (sideStrip)
                      Positioned(
                        left: insets.left,
                        right: safe.right + margin,
                        bottom: safe.bottom + margin,
                        height: 48,
                        child: floating(strip, 16),
                      ),
                    place(
                      top: true,
                      height: topHeight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: signHeight, child: direction(dense)),
                          if (showStrip && !sideStrip) ...[
                            SizedBox(height: gap),
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 4 : 12,
                              ),
                              child: SizedBox(
                                height: 48,
                                child: floating(strip, 16),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    place(
                      height: bottomHeight,
                      child: Column(
                        children: [
                          SizedBox(
                            height: speedSize,
                            child: Row(
                              spacing: 10,
                              children: [
                                Semantics(
                                  label: 'Vitesse · $speedText km/h',
                                  excludeSemantics: true,
                                  child: Container(
                                    width: speedSize,
                                    height: speedSize,
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: panel,
                                      gradient: colors == null
                                          ? null
                                          : LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              // Keep the unit on solid panel color.
                                              stops: const [0, .65],
                                              colors: [
                                                colors.secondaryContainer,
                                                panel,
                                              ],
                                            ),
                                      boxShadow: shadow,
                                      border: Border.all(
                                        color: accent,
                                        width: 3,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Expanded(
                                          flex: 7,
                                          child: Center(
                                            child: fit(
                                              speedText,
                                              32,
                                              ink,
                                              weight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 3,
                                          child: Center(
                                            child: fit('km/h', 12, accent),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (warning != null)
                                  Expanded(child: floating(warning, 16))
                                else if (cycleInfo != null && status == null)
                                  Flexible(
                                    child: floating(
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 9,
                                          horizontal: 12,
                                        ),
                                        child: fit(cycleInfo, 14, focus),
                                      ),
                                      12,
                                      color: panel,
                                    ),
                                  )
                                else if (status != null)
                                  Flexible(
                                    child: floating(
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 9,
                                          horizontal: 12,
                                        ),
                                        child: fit(status, 12, focus),
                                      ),
                                      12,
                                      color: panel,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          SizedBox(height: gap),
                          SizedBox(
                            height: dockHeight,
                            child: instruments(dense),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Shares the space beside the speedometer, outside the map's clear viewport.
class GuideFeedbackBanner extends StatelessWidget {
  final String message;
  final String? detail;
  final bool day;
  final VoidCallback? onUndo;

  const GuideFeedbackBanner({
    super.key,
    required this.message,
    required this.day,
    this.detail,
    this.onUndo,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, ink) = guideBannerColors(context, day: day);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            spacing: 6,
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: LayoutBuilder(
                    builder: (context, constraints) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: constraints.maxWidth,
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.15,
                          child: Text.rich(
                            TextSpan(
                              text: message,
                              style: TextStyle(
                                color: ink,
                                fontSize: 13,
                                height: 1.16,
                                fontWeight: FontWeight.w700,
                              ),
                              children: [
                                if (detail case final text?)
                                  TextSpan(
                                    text: '\n$text',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (onUndo != null)
                TextButton(
                  onPressed: onUndo,
                  style: TextButton.styleFrom(
                    foregroundColor: ink,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 58),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Annuler'),
                    ),
                  ),
                ),
            ],
          ),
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
    final (bg, color) = guideBannerColors(
      context,
      day: day,
      urgent: alert.urgent,
    );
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
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                spacing: 6,
                children: [
                  Icon(alert.icon, size: 22, color: color),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          flex: 4,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              alert.title,
                              style: TextStyle(
                                fontSize: 17,
                                color: color,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        if (alert.detail.isNotEmpty)
                          MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.3,
                            child: Text(
                              alert.detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.25,
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (alert.distance != null || more > 0)
                    SizedBox(
                      width: 62,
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
  final VoidCallback? Function(GuideSection) shortcut;
  const _RideStrip({
    required this.scene,
    required this.online,
    required this.ink,
    required this.panel,
    required this.accent,
    required this.shortcut,
  });
  @override
  Widget build(BuildContext context) {
    final count = scene.riders.length;
    final traffic = scene.hazards.where((h) => !h.weather).length;
    final weather = scene.weather;
    Widget item(
      GuideSection section,
      IconData icon,
      String label, {
      bool muted = false,
    }) {
      final tap = shortcut(section);
      final name = switch (section) {
        GuideSection.group => 'Groupe',
        GuideSection.weather => 'Météo',
        _ => 'Trafic',
      };
      return Expanded(
        flex: section == GuideSection.traffic ? 5 : 4,
        child: Semantics(
          label: label.startsWith(name) ? label : '$name · $label',
          button: tap != null,
          onTap: tap,
          excludeSemantics: true,
          child: InkWell(
            onTap: tap,
            child: LayoutBuilder(
              builder: (context, bounds) {
                final narrow = bounds.maxWidth < 86;
                final verbose = label.length > 12;
                final symbol = Icon(
                  icon,
                  size: narrow ? 16 : 20,
                  color: muted ? ink.withValues(alpha: .62) : accent,
                );
                final text = ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.25,
                    child: Text(
                      label,
                      softWrap: verbose,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                );
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: narrow ? 2 : 5),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: narrow
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 2,
                              children: [if (!verbose) symbol, text],
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 5,
                              children: [
                                if (!verbose || bounds.maxWidth >= 138) symbol,
                                text,
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    }

    final divider = Center(
      child: Container(width: 1, height: 20, color: ink.withValues(alpha: .15)),
    );
    return Material(
      borderRadius: BorderRadius.circular(16),
      color: panel,
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (scene.hasCrew)
            item(
              GuideSection.group,
              Icons.groups_rounded,
              scene.connected
                  ? '$count pilote${count > 1 ? 's' : ''}'
                  : 'Hors ligne',
              muted: !scene.connected,
            ),
          if (scene.hasCrew && online) divider,
          if (online) ...[
            item(
              GuideSection.weather,
              switch (weather?.code) {
                0 || 1 => Icons.wb_sunny_rounded,
                95 || 96 || 99 => Icons.thunderstorm_rounded,
                61 || 63 || 65 || 80 || 81 || 82 => Icons.water_drop_rounded,
                71 || 73 || 75 || 77 || 85 || 86 => Icons.ac_unit_rounded,
                _ => Icons.cloud_outlined,
              },
              !scene.weatherEnabled
                  ? 'Météo +'
                  : weather?.temperature != null
                  ? '${weather!.temperature!.round()} °C'
                  : weather?.summary ?? (scene.loading ? 'Météo…' : 'Météo —'),
              muted: weather == null,
            ),
            divider,
            item(
              GuideSection.traffic,
              Icons.traffic_rounded,
              scene.trafficAvailable
                  ? traffic == 0
                        ? 'Aucun incident signalé'
                        : 'Trafic · $traffic'
                  : scene.loading
                  ? 'Trafic…'
                  : 'Trafic indisponible',
              muted: !scene.trafficAvailable,
            ),
          ],
        ],
      ),
    );
  }
}

String? cycleReadout(GuideSession session, bool sport) {
  final route = session.current;
  final ascent = route.elevation?.at(session.at, route.length);
  final pause = route.checkpoints
      .where((p) => p.pause > 0 && p.at > session.at)
      .firstOrNull;
  if (!sport && pause != null) {
    return 'Pause dans ${guideDistance(pause.at - session.at)}';
  }
  if (ascent == null) return sport ? 'Pente inconnue' : null;
  final grade = '${ascent.grade.toStringAsFixed(1).replaceFirst('.', ',')} %';
  if (ascent.climb == null) return 'Pente · $grade';
  return sport
      ? '$grade · +${ascent.climb} m'
      : 'Sommet dans ${guideDistance(ascent.distance!.toDouble())} · +${ascent.climb} m';
}
