import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/journey/navigation/guide_panel.dart';
import 'package:material_ui/material_ui.dart';

import 'crew_tracker.dart';
import 'crew_watch.dart';

extension _Presentation on CrewNotice {
  IconData get icon => switch (concern) {
    Concern.offRoute => Icons.wrong_location_outlined,
    Concern.stopped => Icons.pause_circle_outline_rounded,
    Concern.separated => Icons.social_distance_rounded,
    Concern.stale => Icons.gps_off_rounded,
    Concern.pause => Icons.local_cafe_outlined,
  };
  String get label => switch (concern) {
    Concern.offRoute => 'Hors tracé · ${guideDistance(value)}',
    Concern.stopped => 'Immobile · ${(value / 60).floor()} min',
    Concern.separated => 'Écart · ${guideDistance(value)}',
    Concern.stale => 'Position ancienne',
    Concern.pause => 'Pause confirmée',
  };
  String? get detail => switch (concern) {
    Concern.stopped => 'Arrêt à vérifier avec le pilote',
    Concern.separated => 'Écart avec le pilote le plus proche',
    Concern.stale =>
      'Dernière position il y a ${(value / 60).floor()} min · arrêt inconnu',
    _ => null,
  };
}

/// Read-only even at rest. The map and navigation controls retain their own space.
class CrewBanner extends StatelessWidget {
  const CrewBanner({super.key, required this.watch});
  final CrewWatch watch;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: watch,
    builder: (context, _) {
      final c = Theme.of(context).colorScheme;
      final ink = c.isClub ? c.onCopper : const Color(0xff171917);
      final notices =
          watch.report?.notices.where((n) => n.urgent).toList() ?? [];
      final notice = notices.firstOrNull;
      final duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220);
      return Semantics(
        liveRegion: true,
        child: AnimatedSize(
          alignment: Alignment.topCenter,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: notice == null
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      colors: c.isClub
                          ? [c.copper, Color.lerp(c.copper, c.onPrimary, .16)!]
                          : const [Color(0xffffc182), Color(0xffff9d5a)],
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                    child: Row(
                      spacing: 8,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: ink.withValues(alpha: .09),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(notice.icon, color: ink, size: 21),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                notice.member.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                notice.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (notices.length > 1) Text('+${notices.length - 1}'),
                      ],
                    ),
                  ),
                ),
        ),
      );
    },
  );
}

class CrewPanel extends StatelessWidget {
  final CrewReport report;
  final bool connected, loading, busy;
  final ValueChanged<Meeting> onJoin;
  const CrewPanel({
    super.key,
    required this.report,
    required this.connected,
    required this.loading,
    required this.busy,
    required this.onJoin,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final meeting = report.meeting;
    final warning = report.notices.any((n) => n.urgent);
    final accent = warning ? c.tertiary : c.secondary;
    final secondary = TextStyle(
      color: c.onPrimaryContainer,
      fontSize: 13,
      height: 1.35,
    );
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withValues(alpha: .28)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              accent.withValues(alpha: .085),
              c.primaryContainer,
            ),
            c.primaryContainer,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (report.marshal) ...[
            Row(
              spacing: 10,
              children: [
                Icon(Icons.radar_rounded, color: accent),
                Expanded(
                  child: Text(
                    'Mon groupe',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            if (!connected)
              Text(
                'Suivi en direct interrompu. Les positions ne sont plus vérifiées.',
                style: secondary,
              )
            else if (report.notices.isEmpty)
              Text(
                'Seules les positions partagées sont suivies. Les alertes s’affichent ici, dans Ride et pendant le guidage.',
                style: secondary,
              )
            else
              for (final notice in report.notices)
                Row(
                  spacing: 12,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (notice.urgent ? c.tertiary : c.secondary)
                            .withValues(alpha: .12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        notice.icon,
                        size: 20,
                        color: notice.urgent ? c.tertiary : c.secondary,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            notice.member.name,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            notice.label,
                            style: TextStyle(
                              color: notice.urgent ? c.tertiary : c.secondary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (notice.detail case final detail?)
                            Text(detail, style: secondary),
                        ],
                      ),
                    ),
                  ],
                ),
            const Divider(height: 1),
          ],
          if (meeting != null) ...[
            Row(
              spacing: 12,
              children: [
                Icon(
                  meeting.finish
                      ? Icons.flag_outlined
                      : Icons.pin_drop_outlined,
                  color: c.secondary,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        meeting.finish
                            ? 'Point suggéré · Arrivée de l’étape'
                            : 'Point suggéré · Pause prévue',
                        style: secondary,
                      ),
                      Text(
                        meeting.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => onJoin(meeting),
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.directions_rounded),
              label: Text(
                busy ? 'Calcul en cours…' : 'Rejoindre le groupe',
                textAlign: TextAlign.center,
              ),
            ),
          ] else if (loading)
            const LinearProgressIndicator()
          else
            Text(
              'Tracé indisponible. Convenez d’un point de regroupement avec les autres.',
              style: secondary,
            ),
        ],
      ),
    );
  }
}
