import 'package:hollybike/theme/holly_theme.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'inbox.dart';

IconData alertIcon(String category) => switch (category) {
  'registration' => Icons.how_to_reg_rounded,
  'changes' => Icons.edit_calendar_rounded,
  'day' => Icons.calendar_today_rounded,
  'hour' => Icons.alarm_rounded,
  'recap' => Icons.photo_library_outlined,
  _ => Icons.route_rounded,
};

class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.item,
    required this.onToggle,
    required this.onOpen,
  });
  final InboxEntry item;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final due = item.due;
    final expired = due != null && !DateTime.now().isBefore(due);
    final actionable = item.event != null;
    final category = item.category;
    final (label, accent) = switch (category) {
      'registration' when expired => ('Liste d’attente', c.outline),
      'registration' when due != null => ('Place disponible', c.copper),
      'registration' => ('Inscription', c.secondary),
      'changes' => ('Mise à jour', c.tertiary),
      'recap' => ('Souvenirs', HollyTheme.gallery(c.brightness)),
      'day' || 'hour' => ('Départ', HollyTheme.scheduled(c.brightness)),
      _ => ('Nouvelle sortie', c.secondary),
    };
    final date = due ?? item.departure;
    final detail = date == null
        ? null
        : DateFormat('d MMM · HH:mm', 'fr_FR').format(date);
    final remaining = item.departure?.difference(DateTime.now()).inMinutes;
    final message = switch (category) {
      'registration' when expired => 'Le délai de confirmation est passé.',
      'hour' ||
      'day' when remaining != null && remaining < 0 => 'Rappel de départ',
      'hour' || 'day' when remaining != null && remaining < 60 =>
        remaining <= 1
            ? 'Départ imminent.'
            : 'Départ dans $remaining min. Retrouvez le point de rendez-vous.',
      'day' => 'Pensez à télécharger la balade avant le départ.',
      _ => item.body,
    };
    final color = item.seen ? c.outline : accent;
    final round = BorderRadius.circular(20);
    return AnimatedContainer(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        borderRadius: round,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              color.withValues(alpha: item.seen ? .01 : .11),
              c.primaryContainer,
            ),
            item.seen
                ? c.primaryContainer.withValues(alpha: .42)
                : c.primaryContainer,
          ],
        ),
        border: Border.all(
          color: color.withValues(alpha: item.seen ? .14 : .34),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: actionable || !item.seen ? onOpen : null,
          borderRadius: round,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withValues(alpha: .13),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          alertIcon(category),
                          size: 19,
                          color: color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      DateFormat.Hm('fr_FR').format(item.created),
                      style: TextStyle(color: c.outline, fontSize: 12),
                    ),
                    IconButton(
                      tooltip: item.seen
                          ? 'Marquer comme non lu'
                          : 'Marquer comme lu',
                      onPressed: onToggle,
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          item.seen
                              ? Icons.drafts_outlined
                              : Icons.mark_email_unread_rounded,
                          key: ValueKey(item.seen),
                          color: color,
                          size: 19,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(3, 5, 6, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: item.seen
                                    ? FontWeight.w600
                                    : FontWeight.w800,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              message,
                              style: TextStyle(
                                color: c.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                            if (detail != null && !expired) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Icon(
                                    due != null
                                        ? Icons.hourglass_bottom_rounded
                                        : Icons.schedule_rounded,
                                    color: accent,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      due == null ? detail : 'Avant le $detail',
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (actionable) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: c.outline,
                          size: 20,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
