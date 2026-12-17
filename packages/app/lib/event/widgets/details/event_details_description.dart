import 'package:material_ui/material_ui.dart';

class EventDetailsDescription extends StatefulWidget {
  final String? description;

  const EventDetailsDescription({super.key, this.description});

  @override
  State<EventDetailsDescription> createState() =>
      _EventDetailsDescriptionState();
}

class _EventDetailsDescriptionState extends State<EventDetailsDescription> {
  bool _expanded = false;

  @override
  void didUpdateWidget(EventDetailsDescription oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.description != oldWidget.description) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.description?.trim();
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final style = DefaultTextStyle.of(context).style.copyWith(
      color: scheme.onPrimary.withValues(alpha: .86),
      fontSize: 14,
      height: 1.5,
      fontVariations: const [FontVariation.weight(460)],
    );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Material(
      color: scheme.primaryContainer.withValues(alpha: .75),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.onPrimary.withValues(alpha: .1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 3,
          )..layout(maxWidth: constraints.maxWidth - 32);
          final expandable = painter.didExceedMaxLines;
          painter.dispose();
          final open = _expanded && expandable;
          final body = Text(
            text,
            style: style,
            maxLines: open ? null : 3,
            overflow: open ? TextOverflow.visible : TextOverflow.ellipsis,
          );
          return InkWell(
            onTap: expandable
                ? () => setState(() => _expanded = !_expanded)
                : null,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (duration == Duration.zero)
                    body
                  else
                    AnimatedSize(
                      alignment: Alignment.topLeft,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: body,
                    ),
                  if (expandable) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            open ? 'Réduire' : 'Lire la suite',
                            style: TextStyle(
                              color: scheme.secondary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: open ? 0.5 : 0,
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: scheme.secondary,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
