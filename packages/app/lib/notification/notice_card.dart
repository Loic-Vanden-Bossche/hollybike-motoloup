import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/holly_mark.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'background/notification_nav_intent.dart';
import 'inbox.dart';

IconData alertIcon(String category) => switch (category) {
  'registration' => Icons.how_to_reg_rounded,
  'changes' => Icons.edit_calendar_rounded,
  'weather' => Icons.thunderstorm_rounded,
  'day' => Icons.event_available_rounded,
  'hour' => Icons.alarm_rounded,
  'recap' => Icons.photo_library_outlined,
  'club' => Icons.two_wheeler_rounded,
  _ => Icons.notifications_outlined,
};

Color alertAccent(ColorScheme c, String category) => switch (category) {
  'changes' => c.tertiary,
  'recap' => HollyTheme.gallery(c.brightness),
  'hour' || 'weather' => c.copper,
  'day' => HollyTheme.scheduled(c.brightness),
  _ => c.secondary,
};

DateTime? _deadline(InboxEntry item) => switch (item.category) {
  'registration' => item.due,
  'day' || 'hour' || 'weather' => item.departure,
  _ => null,
};

/// Give the nearest unread deadline a single prominent spot.
InboxEntry? nextRideAlert(Iterable<InboxEntry> entries, DateTime now) {
  InboxEntry? first;
  DateTime? earliest;
  for (final item in entries) {
    if (item.event == null || item.seen) continue;
    final deadline = _deadline(item);
    if (deadline == null || !deadline.isAfter(now)) continue;
    if (earliest == null || deadline.isBefore(earliest)) {
      earliest = deadline;
      first = item;
    }
  }
  return first;
}

String _time(DateTime date, DateTime now) {
  final clock = DateFormat.Hm('fr_FR').format(date);
  if (DateUtils.isSameDay(now, date)) return 'Aujourd’hui à $clock';
  if (DateUtils.isSameDay(DateUtils.addDaysToDate(now, 1), date)) {
    return 'Demain à $clock';
  }
  return DateFormat('d MMM · HH:mm', 'fr_FR').format(date);
}

String _remaining(DateTime date, DateTime now) {
  final left = date.difference(now);
  if (left < const Duration(minutes: 1)) return '< 1 min';
  final minutes = (left.inMilliseconds / Duration.millisecondsPerMinute).ceil();
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return '${minutes ~/ 60} h${rest == 0 ? '' : ' ${rest.toString().padLeft(2, '0')}'}';
}

class NoticeMark extends StatelessWidget {
  final IconData icon;
  final bool urgent;
  const NoticeMark({super.key, required this.icon, required this.urgent});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: 44,
      child: Stack(
        children: [
          const CustomPaint(size: Size.square(38), painter: HollyMarkPainter()),
          Positioned(
            right: 0,
            bottom: 0,
            child: CircleAvatar(
              radius: 11,
              backgroundColor: urgent ? c.copper : c.secondary,
              child: Icon(
                icon,
                size: 14,
                color: urgent ? c.onCopper : c.onSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.item,
    required this.now,
    required this.onToggle,
    required this.onOpen,
    this.featured = false,
    this.superseded = false,
  });
  final InboxEntry item;
  final DateTime now;
  final VoidCallback onToggle;
  final ValueChanged<NoticeTarget> onOpen;
  final bool featured;
  final bool superseded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final actionable = item.event != null;
    final deadline = _deadline(item);
    final upcoming =
        actionable && !superseded && deadline != null && deadline.isAfter(now);
    final departure = item.departure;
    final offer = item.category == 'registration' && deadline != null;
    final reminder = item.category == 'day' || item.category == 'hour';
    final icon = offer ? Icons.event_seat_outlined : alertIcon(item.category);
    final label = switch (item.category) {
      'registration' when offer =>
        upcoming ? 'Place proposée' : 'Liste d’attente',
      'registration' => 'Inscription',
      'changes' => 'Mise à jour',
      'weather' => 'Alerte météo',
      'recap' => 'Bilan de la sortie',
      'day' || 'hour' => 'Départ',
      'club' => 'Nouvelle sortie',
      _ => 'HollyBike',
    };
    final message = switch (item.category) {
      _ when !actionable => item.body,
      _ when superseded && deadline != null =>
        'Une notification plus récente concerne cette sortie.',
      'registration' when offer && !upcoming =>
        'Le délai de confirmation est passé.',
      'weather' when deadline != null && !upcoming =>
        'Prévision archivée. Consultez la météo actualisée de la sortie.',
      'hour' || 'day' when deadline != null && !upcoming =>
        'L’heure de départ est passée.',
      'hour' when upcoming =>
        'Retrouvez le point de rendez-vous et votre groupe.',
      'day' when upcoming => 'Pensez à télécharger la balade avant le départ.',
      _ => item.body,
    };
    final color = item.seen
        ? c.outline
        : offer && upcoming
        ? c.copper
        : alertAccent(c, item.category);
    final selected = featured && upcoming && actionable;
    final commands = <(NoticeTarget, IconData, String)>[
      if (offer && upcoming)
        (NoticeTarget.info, Icons.event_seat_outlined, 'Voir la place'),
      if (actionable &&
          item.category == 'registration' &&
          !offer &&
          !superseded)
        (NoticeTarget.group, Icons.groups_rounded, 'Voir le groupe'),
      if (item.category == 'weather' && upcoming) ...[
        (NoticeTarget.weather, Icons.cloud_outlined, 'Prévisions'),
        (NoticeTarget.radar, Icons.radar_rounded, 'Radar'),
      ],
      if (reminder && upcoming) ...[
        (NoticeTarget.map, Icons.map_outlined, 'Carte'),
        (NoticeTarget.group, Icons.groups_rounded, 'Groupe'),
      ],
      if (actionable && item.category == 'recap') ...[
        (NoticeTarget.group, Icons.flag_outlined, 'Bilan'),
        (NoticeTarget.photos, Icons.photo_library_outlined, 'Souvenirs'),
      ],
    ];
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(selected ? 24 : 20),
      side: BorderSide(color: color.withValues(alpha: selected ? .4 : .16)),
    );
    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(292);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: item.seen
            ? c.primaryContainer.withValues(alpha: .64)
            : c.primaryContainer,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: selected
              ? BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: .14),
                      color.withValues(alpha: .01),
                    ],
                  ),
                )
              : null,
          child: InkWell(
            onTap: actionable || !item.seen
                ? () => onOpen(
                    item.category == 'weather' && upcoming
                        ? NoticeTarget.weather
                        : NoticeTarget.info,
                  )
                : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 5, 6, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (selected && !compact)
                        NoticeMark(
                          icon: icon,
                          urgent:
                              offer ||
                              item.category == 'hour' ||
                              item.category == 'weather',
                        )
                      else
                        Icon(icon, color: color, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              selected
                                  ? _time(item.created, now)
                                  : DateFormat.Hm('fr_FR').format(item.created),
                              style: TextStyle(color: c.outline, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: item.seen
                            ? 'Marquer comme non lu'
                            : 'Marquer comme lu',
                        onPressed: onToggle,
                        icon: Icon(
                          item.seen
                              ? Icons.drafts_outlined
                              : Icons.mark_email_unread_rounded,
                          color: color,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: selected ? 8 : 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: selected ? 21 : 18,
                            fontWeight: item.seen
                                ? FontWeight.w600
                                : FontWeight.w800,
                            height: 1.24,
                          ),
                        ),
                      ),
                      if (actionable)
                        Icon(
                          Icons.chevron_right_rounded,
                          color: c.outline,
                          size: 20,
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: 10),
                    child: Text(
                      message,
                      style: TextStyle(color: c.onSurfaceVariant, height: 1.4),
                    ),
                  ),
                  if (upcoming) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 3,
                            children: [
                              if (selected)
                                Text(
                                  offer ? 'Temps restant' : 'Départ dans',
                                  style: TextStyle(
                                    color: c.outline,
                                    fontSize: 13,
                                  ),
                                ),
                              if (selected)
                                Text(
                                  _remaining(deadline, now),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: color,
                                  ),
                                ),
                              Text(
                                _time(deadline, now),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: color,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (selected && !compact)
                          const SizedBox(
                            width: 108,
                            height: 44,
                            child: RideTrail(),
                          ),
                        const SizedBox(width: 10),
                      ],
                    ),
                  ] else if (actionable &&
                      !superseded &&
                      deadline == null &&
                      departure != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Départ · ${_time(departure, now)}',
                      style: theme.textTheme.titleSmall?.copyWith(color: color),
                    ),
                  ],
                  if (commands.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12, right: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (target, icon, text) in commands)
                            if (offer)
                              FilledButton.icon(
                                onPressed: () => onOpen(target),
                                icon: Icon(icon, size: 18),
                                label: Text(text, textAlign: TextAlign.center),
                              )
                            else
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: () => onOpen(target),
                                icon: Icon(icon, size: 18),
                                label: Text(text),
                              ),
                        ],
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
