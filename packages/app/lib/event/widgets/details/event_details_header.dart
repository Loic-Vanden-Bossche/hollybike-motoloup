import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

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
    final c = Theme.of(context).colorScheme;
    final shade = c.isClub ? c.photoBackdrop : const Color(0xff030d12);
    final dateText = c.isClub ? c.onSecondary : Colors.white;
    final titleInk = c.photoInk;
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
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              shade.withAlpha(0x70),
              shade.withAlpha(0x18),
              shade.withAlpha(0x85),
              shade.withAlpha(0xf5),
            ],
            stops: const [0, .24, .56, 1],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                color: c.isClub ? c.secondary : const Color(0xb5102026),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: titleInk.withAlpha(61)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today_rounded, color: dateText, size: 14),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      DateFormat("d MMM yyyy · HH:mm", "fr_FR").format(date),
                      style: TextStyle(
                        color: dateText,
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
                color: titleInk,
                fontSize: titleSize,
                fontVariations: const [FontVariation.weight(760)],
                height: 1.14,
                shadows: [
                  Shadow(
                    blurRadius: 10,
                    color: c.isClub ? shade : Colors.black87,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
