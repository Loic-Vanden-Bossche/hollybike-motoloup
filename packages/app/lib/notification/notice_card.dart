import 'package:hollybike/association/club_scope.dart';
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
  'recap' => c.gallery,
  'hour' || 'weather' => c.copper,
  'day' => c.scheduled,
  _ => c.secondary,
};

DateTime? _deadline(InboxEntry item) => switch (item.category) {
  'registration' => item.due,
  'day' || 'hour' || 'weather' => item.departure,
  _ => null,
};

typedef RideNotice = ({
  InboxEntry item,
  InboxEntry? reminder,
  DateTime created,
  bool featured,
  bool superseded,
});

/// Keep one chronological slot for an upcoming departure and its warning.
/// The server returns newest first. Changes invalidate older bulletins, but a
/// reminder cannot supersede a seat offer or another stage's weather report.
List<RideNotice> rideNotices(
  List<InboxEntry> entries,
  DateTime now, {
  List<PendingOffer>? currentOffers,
}) {
  final latest = <(int, DateTime?, String), InboxEntry>{};
  final closed = <int>{};
  final superseded = <InboxEntry>{};
  InboxEntry? first;
  DateTime? earliest;
  for (final item in entries) {
    final event = item.event;
    if (event == null) continue;
    final kind = switch (item.category) {
      'hour' || 'day' => 'reminder',
      _ => item.category,
    };
    final departure = kind == 'registration' ? null : item.departure;
    final key = (event, departure, kind);
    if ((kind == 'registration' && item.due != null && currentOffers != null) ||
        closed.contains(event) ||
        latest.containsKey(key)) {
      superseded.add(item);
      continue;
    }
    latest[key] = item;
    if (kind == 'changes' ||
        kind == 'recap' ||
        (kind == 'registration' && item.due == null)) {
      closed.add(event);
    }
    final deadline = _deadline(item);
    if (item.seen || deadline == null || !deadline.isAfter(now)) continue;
    if (earliest == null ||
        deadline.isBefore(earliest) ||
        (deadline.isAtSameMomentAs(earliest) && kind == 'registration')) {
      earliest = deadline;
      first = item;
    }
  }

  final result = <RideNotice>[];
  final paired = <InboxEntry>{};
  for (final entry in entries) {
    if (paired.contains(entry)) continue;
    var item = entry;
    InboxEntry? reminder;
    final event = entry.event;
    final departure = entry.departure;
    if (event != null &&
        departure != null &&
        departure.isAfter(now) &&
        !superseded.contains(entry) &&
        const {'hour', 'day', 'weather'}.contains(entry.category)) {
      final weather = latest[(event, departure, 'weather')];
      if (weather != null) {
        item = weather;
        reminder = latest[(event, departure, 'reminder')];
        if (reminder != null) paired.addAll([weather, reminder]);
      }
    }
    final featured = first != null && (item == first || reminder == first);
    final notice = (
      item: item,
      reminder: reminder,
      created: entry.created,
      featured: featured,
      superseded: superseded.contains(item),
    );
    if (featured) {
      result.insert(0, notice);
    } else {
      result.add(notice);
    }
  }
  return result;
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
          if (ClubScope.brandedOf(context) case final club?)
            ClubLogo(club, size: 38)
          else
            const ClubIllustration(
              child: CustomPaint(
                size: Size.square(38),
                painter: HollyMarkPainter(),
              ),
            ),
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
    this.reminder,
    this.featured = false,
    this.superseded = false,
  });
  final InboxEntry item;
  final DateTime now;
  final InboxEntry? reminder;
  final ValueChanged<InboxEntry> onToggle;
  final void Function(InboxEntry, NoticeTarget) onOpen;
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
    final opening = switch (item.screen) {
      'welcome' => NoticeTarget.welcome,
      'saddles' => NoticeTarget.saddles,
      'registration' => NoticeTarget.registration,
      _ => null,
    };
    final isReminder = item.category == 'day' || item.category == 'hour';
    final icon = offer ? Icons.event_seat_outlined : alertIcon(item.category);
    final label = switch (item.category) {
      'registration' when offer =>
        upcoming ? 'Place proposée' : 'Liste d’attente',
      'registration' => 'Inscription',
      'changes' => 'Mise à jour',
      'weather' => 'Alerte météo',
      'recap' => 'Bilan de la sortie',
      'day' || 'hour' => 'Départ',
      'club' => actionable ? 'Nouvelle sortie' : 'Vie du club',
      _ => ClubScope.brandedOf(context)?.name ?? 'HollyBike',
    };
    final message = switch (item.category) {
      _ when !actionable => item.body,
      'registration' when superseded && offer =>
        'Cette proposition n’est plus en attente.',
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
      'day' when upcoming => 'Pensez à télécharger la sortie avant le départ.',
      _ => item.body,
    };
    final color = item.seen
        ? c.outline
        : offer && upcoming
        ? c.copper
        : alertAccent(c, item.category);
    final selected = featured && upcoming && actionable;
    const directions = [
      (NoticeTarget.map, Icons.map_outlined, 'Carte'),
      (NoticeTarget.group, Icons.groups_rounded, 'Groupe'),
    ];
    final commands = <(NoticeTarget, IconData, String)>[
      if (offer && actionable && !superseded)
        (
          NoticeTarget.registration,
          Icons.event_seat_outlined,
          upcoming ? 'Voir la place' : 'Mon inscription',
        ),
      if (actionable &&
          item.category == 'registration' &&
          !offer &&
          !superseded)
        switch (opening) {
          NoticeTarget.welcome || NoticeTarget.saddles => (
            opening!,
            Icons.chat_bubble_outline,
            'Mon échange',
          ),
          NoticeTarget.registration => (
            NoticeTarget.registration,
            Icons.how_to_reg_outlined,
            'Mon inscription',
          ),
          _ => (NoticeTarget.group, Icons.groups_rounded, 'Voir le groupe'),
        },
      if (item.category == 'weather' && upcoming) ...[
        (NoticeTarget.weather, Icons.cloud_outlined, 'Prévisions'),
        (NoticeTarget.radar, Icons.radar_rounded, 'Radar'),
      ],
      if (isReminder && upcoming) ...directions,
      if (actionable && item.category == 'recap') ...[
        (NoticeTarget.group, Icons.flag_outlined, 'Bilan'),
        (NoticeTarget.photos, Icons.photo_library_outlined, 'Souvenirs'),
      ],
    ];
    Widget toggle(InboxEntry item, Color color) => IconButton(
      tooltip: item.seen ? 'Marquer comme non lu' : 'Marquer comme lu',
      onPressed: () => onToggle(item),
      icon: Icon(
        item.seen ? Icons.drafts_outlined : Icons.mark_email_unread_rounded,
        color: color,
        size: 20,
      ),
    );
    Widget buttons(
      InboxEntry source,
      List<(NoticeTarget, IconData, String)> commands,
    ) => Padding(
      padding: const EdgeInsets.only(top: 12, right: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (target, icon, text) in commands)
            if (offer)
              FilledButton.icon(
                onPressed: () => onOpen(source, target),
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
                onPressed: () => onOpen(source, target),
                icon: Icon(icon, size: 18),
                label: Text(text),
              ),
        ],
      ),
    );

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
                    item,
                    opening ??
                        (offer
                            ? NoticeTarget.registration
                            : item.category == 'weather' && upcoming
                            ? NoticeTarget.weather
                            : NoticeTarget.info),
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
                      toggle(item, color),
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
                  if (commands.isNotEmpty) buttons(item, commands),
                  if (reminder case final other?) ...[
                    const Divider(height: 24),
                    InkWell(
                      onTap: () => onOpen(other, NoticeTarget.info),
                      child: Row(
                        children: [
                          Icon(
                            alertIcon(other.category),
                            size: 20,
                            color: other.seen ? c.outline : c.secondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              other.category == 'day'
                                  ? 'Rappel de départ · Téléchargez le parcours'
                                  : 'Rappel de départ · Retrouvez le groupe au rendez-vous',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: other.seen ? c.outline : c.secondary,
                              ),
                            ),
                          ),
                          toggle(other, other.seen ? c.outline : c.secondary),
                        ],
                      ),
                    ),
                    buttons(other, directions),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
