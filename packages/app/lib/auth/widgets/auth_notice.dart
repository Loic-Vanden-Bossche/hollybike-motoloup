import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

/// The message must remain readable even when the form was submitted
/// from the bottom of a small viewport, or using the keyboard.
class AuthNotice extends StatefulWidget {
  final String message;
  final bool success;
  final double alignment;

  const AuthNotice(
    this.message, {
    super.key,
    this.success = false,
    this.alignment = .25,
  });

  @override
  State<AuthNotice> createState() => _AuthNoticeState();
}

class _AuthNoticeState extends State<AuthNotice> {
  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(AuthNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message != oldWidget.message) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(context, alignment: widget.alignment);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = widget.success ? scheme.secondary : scheme.error;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: .35)),
        ),
        padding: const EdgeInsets.all(RideSpacing.gap),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              widget.success
                  ? Icons.mark_email_read_outlined
                  : Icons.error_outline_rounded,
              size: 20,
              color: accent,
            ),
            const SizedBox(width: RideSpacing.small),
            Expanded(
              child: Text(
                widget.message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
