import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:intl/intl.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';

import '../club_date_band.dart';
import '../event_cover.dart';

class EventDetailsHeader extends StatelessWidget {
  final MinimalEvent event;
  final bool animate;
  final double? statusBarInset;
  final String uniqueKey;

  const EventDetailsHeader({
    super.key,
    required this.animate,
    this.statusBarInset,
    required this.event,
    required this.uniqueKey,
  });

  @override
  Widget build(BuildContext context) {
    final date = event.startDate.toLocal();
    final club = ClubScope.customOf(context);
    if (club?.roadbook == true) {
      final theme = Theme.of(context);
      return EventCover(
        event: event,
        uniqueKey: uniqueKey,
        animate: animate,
        foreground: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height:
                  (statusBarInset ?? MediaQuery.viewPaddingOf(context).top) +
                  Hud.appBarHeight +
                  114,
            ),
            ClubDateBand(date, showYear: true),
            Container(
              color: theme.colorScheme.primary,
              padding: const EdgeInsets.all(RideSpacing.inset),
              child: Text(
                event.name.toUpperCase(),
                style: theme.textTheme.titleLarge,
                semanticsLabel: event.name,
              ),
            ),
          ],
        ),
      );
    }
    final titleSize = MediaQuery.sizeOf(context).width < 350 ? 23.0 : 26.0;
    return EventCover(
      event: event,
      uniqueKey: uniqueKey,
      animate: animate,
      // Reserve room for the floating actions, then grow with both text blocks.
      foreground: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 260),
        alignment: Alignment.bottomLeft,
        padding: EdgeInsets.fromLTRB(
          RideSpacing.inset,
          (statusBarInset ?? MediaQuery.viewPaddingOf(context).top) +
              Hud.appBarHeight +
              RideSpacing.gap,
          RideSpacing.inset,
          RideSpacing.inset,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x70030d12),
              Color(0x18030d12),
              Color(0x85030d12),
              Color(0xf5030d12),
            ],
            stops: [0, .24, .56, 1],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                color: club == null ? const Color(0xb5102026) : Colors.black87,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white24),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      DateFormat("d MMM yyyy · HH:mm", "fr_FR").format(date),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: RideSpacing.gap),
            Text(
              event.name,
              style: TextStyle(
                color: Colors.white,
                fontSize: titleSize,
                fontVariations: const [FontVariation.weight(760)],
                height: 1.14,
                shadows: const [Shadow(blurRadius: 10, color: Colors.black87)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
