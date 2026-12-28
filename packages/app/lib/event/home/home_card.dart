import 'package:cached_network_image/cached_network_image.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/journey/type/ride_stage.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/types/weather_trip.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../types/event_details.dart';
import '../types/event_summary.dart';
import '../widgets/club_date_band.dart';
import '../widgets/event_cover.dart';
import '../widgets/event_preview_card/registration_badge.dart';
import 'departure_weather.dart';
import 'home_landscape.dart';
import 'home_plan.dart';

enum HomeAction {
  details,
  registration,
  prepare,
  map,
  weather,
  directions,
  ride,
  film,
  explore,
}

typedef _Shortcut = (HomeAction, IconData, String);

class HomeCard extends StatelessWidget {
  final HomePlan plan;
  final DateTime now;
  final EventDetails? details;
  final DepartureWeather? forecast;
  final EventSummary? summary;
  final bool supportsMap;
  final ValueChanged<HomeAction> onAction;
  const HomeCard({
    super.key,
    required this.plan,
    required this.now,
    required this.onAction,
    this.details,
    this.forecast,
    this.summary,
    this.supportsMap = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final motion =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    Widget fit({required Alignment alignment, required Widget child}) => !motion
        ? child
        : AnimatedSize(
            alignment: alignment,
            duration: _transition,
            curve: Curves.easeOutCubic,
            child: child,
          );
    final club = ClubScope.of(context);
    final custom = club?.custom == true;
    final roadbook = club?.roadbook == true;
    final event = plan.event;
    final phase = plan.phase;
    final memories = phase == HomePhase.memories;
    final steps = details == null
        ? <MinimalJourney>[]
        : RouteWeather.stages(details!);
    final start = steps.firstOrNull?.start;
    final names = [
      start?.placeName,
      start?.cityName,
    ].nonNulls.map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();
    final place = phase == HomePhase.today
        ? names.join(', ')
        : names.lastOrNull;
    final hasMap = steps.any((s) => s.file?.trim().isNotEmpty == true);
    final trip = details == null ? null : WeatherTrip(details!, clock: now);
    final hasWeather =
        trip != null &&
        trip.visible &&
        !trip.early &&
        (trip.places.isNotEmpty || trip.route);
    final canRide =
        supportsMap && details != null && RideStage.current(details!) != null;
    final title =
        event?.name ??
        (club?.tagline?.isNotEmpty == true
            ? club!.tagline!
            : 'Envie de rouler ?');
    final tag = switch (phase) {
      HomePhase.discover => 'À découvrir',
      HomePhase.explore => 'À vous de choisir',
      HomePhase.offered || HomePhase.waiting => plan.countdown(now),
      HomePhase.prepare || HomePhase.today => plan.countdown(now),
      HomePhase.ride => 'En cours',
      HomePhase.memories => 'Retour de sortie',
    };
    final date = event?.startDate.toLocal();
    final calendar = date == null
        ? ''
        : DateFormat('EEE d MMM · HH:mm', 'fr_FR').format(date);
    final hour = date == null ? '' : DateFormat('HH:mm', 'fr_FR').format(date);
    final when = switch (phase) {
      HomePhase.today => 'Aujourd’hui · $hour',
      HomePhase.ride => 'Départ à $hour',
      HomePhase.memories => DateFormat('d MMMM y', 'fr_FR').format(date!),
      _ => calendar,
    };
    final distance = MinimalJourney.getDistanceLabel(
      summary?.plannedMeters ?? event?.distance,
    );
    final count = summary?.participants ?? event?.participantsCount ?? 0;
    final metrics = [
      if (distance.isNotEmpty) distance,
      if (count > 0) '$count inscrit${count == 1 ? '' : 's'}',
      if (memories && summary != null) summary!.gallery,
    ];
    final subline = phase == HomePhase.explore
        ? 'Découvrez les prochaines sorties du club.'
        : place != null &&
              place.isNotEmpty &&
              (phase == HomePhase.today || phase == HomePhase.prepare)
        ? ['Départ à $place', if (distance.isNotEmpty) distance].join('  ·  ')
        : metrics.join('  ·  ');

    final view = (
      HomeAction.details,
      Icons.arrow_forward_rounded,
      roadbook ? 'Voir la balade' : 'Voir la sortie',
    );
    const prepare = (
      HomeAction.prepare,
      Icons.checklist_rounded,
      'Préparer mon départ',
    );
    const map = (HomeAction.map, Icons.map_outlined, 'Itinéraire');
    const weather = (HomeAction.weather, Icons.cloud_outlined, 'Météo');
    final _Shortcut primary = switch (phase) {
      HomePhase.explore => (
        HomeAction.explore,
        Icons.explore_outlined,
        'Découvrir les sorties',
      ),
      HomePhase.waiting => (
        HomeAction.details,
        Icons.hourglass_top_rounded,
        'Consulter ma position sur la liste',
      ),
      HomePhase.offered => (
        HomeAction.registration,
        Icons.confirmation_number_outlined,
        'Confirmer ma place',
      ),
      HomePhase.today when start != null => (
        HomeAction.directions,
        Icons.near_me_rounded,
        'Rejoindre le départ',
      ),
      HomePhase.ride when canRide => (
        HomeAction.ride,
        Icons.two_wheeler_rounded,
        'Mode Ride',
      ),
      HomePhase.memories => (
        HomeAction.details,
        Icons.route_rounded,
        'Voir mon bilan',
      ),
      HomePhase.prepare || HomePhase.today => prepare,
      _ => view,
    };
    final _Shortcut? secondary = switch (phase) {
      HomePhase.memories => (
        HomeAction.film,
        Icons.play_arrow_rounded,
        'Voir le film',
      ),
      HomePhase.today when start != null => (
        HomeAction.prepare,
        Icons.checklist_rounded,
        'Préparatifs',
      ),
      HomePhase.prepare || HomePhase.today when hasWeather => weather,
      HomePhase.ride when hasMap && canRide => map,
      _ => null,
    };
    final open = event == null ? HomeAction.explore : HomeAction.details;
    return Material(
      color: colors.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(custom ? club!.radius : 24),
        side: BorderSide(color: colors.secondary.withValues(alpha: .28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => onAction(open),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    // Landscape devices need less illustration above the
                    // action. Crop the panorama without stretching the scene.
                    if (custom && event != null)
                      SizedBox(
                        height: (MediaQuery.sizeOf(context).height * .24).clamp(
                          100.0,
                          200.0,
                        ),
                        width: double.infinity,
                        child: EventCover(
                          event: event,
                          uniqueKey: 'agenda',
                          animate: false,
                        ),
                      )
                    else ...[
                      LayoutBuilder(
                        builder: (context, box) {
                          final height = MediaQuery.sizeOf(context).height;
                          final limit = (height * .22).clamp(84.0, 150.0);
                          return ClipRect(
                            child: Align(
                              heightFactor: (limit / (box.maxWidth * 150 / 360))
                                  .clamp(0.0, 1.0),
                              child: custom
                                  ? AspectRatio(
                                      aspectRatio: 360 / 150,
                                      child: ColoredBox(
                                        color: colors.primary,
                                        child: Center(
                                          child: ClubLogo(club!, size: 96),
                                        ),
                                      ),
                                    )
                                  : HomeLandscape(
                                      now: now,
                                      sky: forecast?.sky ?? Sky.clear,
                                    ),
                            ),
                          );
                        },
                      ),
                      if (club?.cover case final url?)
                        Positioned.fill(
                          child: Image(
                            image: CachedNetworkImageProvider(url),
                            frameBuilder: fadeImageFrame,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                    ],
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          Flexible(
                            child: _Change(
                              revision: tag,
                              child: _badge(
                                context,
                                phase == HomePhase.ride
                                    ? Icons.radio_button_checked_rounded
                                    : memories
                                    ? Icons.movie_filter_outlined
                                    : phase == HomePhase.discover ||
                                          phase == HomePhase.explore
                                    ? Icons.explore_outlined
                                    : Icons.schedule_rounded,
                                tag,
                              ),
                            ),
                          ),
                          if (!custom &&
                              club?.logo(
                                    colors.brightness == Brightness.dark,
                                  ) !=
                                  null) ...[
                            const Spacer(),
                            ClubLogo(club!),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (roadbook && date != null)
                  ClubDateBand(date, showYear: memories),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (event != null &&
                          (!roadbook ||
                              event.registration != null ||
                              forecast != null)) ...[
                        fit(
                          alignment: Alignment.topLeft,
                          child: SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              spacing: 14,
                              runSpacing: 5,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (!roadbook)
                                  _detail(
                                    context,
                                    Icons.calendar_today_outlined,
                                    when,
                                  ),
                                if (event.registration != null)
                                  RegistrationBadge(event: event),
                                if (forecast != null)
                                  ContentReveal(
                                    animateOnMount: true,
                                    revision: (
                                      forecast!.sky,
                                      forecast!.degrees,
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: hasWeather
                                          ? () => onAction(HomeAction.weather)
                                          : null,
                                      child: Semantics(
                                        label:
                                            'Météo au départ, ${forecast!.label}, ${forecast!.degrees} degrés',
                                        excludeSemantics: true,
                                        child: Tooltip(
                                          message:
                                              '${forecast!.label} au départ · Open-Meteo',
                                          child: _detail(
                                            context,
                                            switch (forecast!.sky) {
                                              Sky.clear =>
                                                Icons.wb_sunny_outlined,
                                              Sky.cloud => Icons.cloud_outlined,
                                              Sky.mist => Icons.foggy,
                                              Sky.rain =>
                                                Icons.water_drop_outlined,
                                              Sky.snow => Icons.ac_unit,
                                              Sky.storm =>
                                                Icons.thunderstorm_outlined,
                                            },
                                            '${forecast!.degrees} °C',
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: roadbook
                                  ? Theme.of(context).textTheme.titleLarge
                                  : TextStyle(
                                      color: colors.onPrimary,
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                      height: 1.16,
                                      letterSpacing: -.55,
                                    ),
                            ),
                          ),
                          fit(
                            alignment: Alignment.centerRight,
                            child: secondary != null || primary.$1 != open
                                ? Icon(
                                    Icons.chevron_right_rounded,
                                    color: colors.secondary,
                                    size: 22,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: _Change(
                          revision: subline,
                          child: subline.isEmpty
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 7),
                                  child: Text(
                                    subline,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.onPrimaryContainer,
                                      fontSize: 13.5,
                                      height: 1.35,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _Change(
            revision: (primary.$1, secondary?.$1),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: LayoutBuilder(
                builder: (_, box) {
                  final first = FilledButton.icon(
                    key: ValueKey(primary.$1),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () => onAction(primary.$1),
                    icon: Icon(primary.$2, size: 19),
                    label: Text(primary.$3, textAlign: TextAlign.center),
                  );
                  if (secondary == null) {
                    return SizedBox(width: double.infinity, child: first);
                  }
                  final second = OutlinedButton.icon(
                    key: ValueKey(secondary.$1),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      minimumSize: const Size(0, 48),
                      foregroundColor: colors.secondary,
                      side: BorderSide(
                        color: colors.secondary.withValues(alpha: .5),
                      ),
                    ),
                    onPressed: () => onAction(secondary.$1),
                    icon: Icon(secondary.$2, size: 18),
                    label: Text(secondary.$3, textAlign: TextAlign.center),
                  );
                  if (box.maxWidth <
                      MediaQuery.textScalerOf(context).scale(296)) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [first, second],
                    );
                  }
                  return Row(
                    spacing: 10,
                    children: [
                      Expanded(child: first),
                      Expanded(child: second),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detail(BuildContext context, IconData icon, String value) {
    final color = Theme.of(context).colorScheme.secondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 7,
      children: [
        Icon(icon, size: 15, color: color),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _badge(BuildContext context, IconData icon, String text) {
    final club = ClubScope.customOf(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: club == null ? const Color(0xe3091c27) : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(club?.radius ?? 18),
        border: Border.all(
          color: club == null ? const Color(0x49ffffff) : scheme.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(
            icon,
            size: 14,
            color: club == null ? const Color(0xff62efd0) : scheme.secondary,
          ),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: club == null ? Colors.white : scheme.onPrimary,
                fontSize: 12,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _transition = Duration(milliseconds: 280);

/// Only a small label or the shortcut row changes. The outgoing controls
/// must no longer receive touches, focus or screen reader announcements.
class _Change extends StatelessWidget {
  const _Change({required this.revision, required this.child});

  final Object revision;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      return child;
    }
    return AnimatedSize(
      duration: _transition,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topLeft,
      child: AnimatedSwitcher(
        duration: _transition,
        reverseDuration: const Duration(milliseconds: 100),
        switchInCurve: const Interval(.23, 1, curve: Curves.easeOutCubic),
        switchOutCurve: Curves.easeInOut,
        transitionBuilder: _fade,
        layoutBuilder: (current, outgoing) => Stack(
          alignment: Alignment.topLeft,
          children: [
            for (final old in outgoing)
              ExcludeSemantics(
                child: ExcludeFocus(child: IgnorePointer(child: old)),
              ),
            ?current,
          ],
        ),
        child: KeyedSubtree(key: ValueKey(revision), child: child),
      ),
    );
  }

  static Widget _fade(Widget child, Animation<double> progress) =>
      AnimatedBuilder(
        animation: progress,
        builder: (_, content) =>
            IgnorePointer(ignoring: progress.value < .3, child: content),
        child: FadeTransition(opacity: progress, child: child),
      );
}
