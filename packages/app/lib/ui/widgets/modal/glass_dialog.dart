/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// A generic glass-effect dialog consistent with [GlassBottomModal].
///
/// - [title] + [onClose] render an optional header row with a close button.
/// - [body] is always required and rendered in a scrollable area.
/// - [actions] are optional; when provided they appear in a row at the bottom.
class GlassDialog extends StatelessWidget {
  final String? title;
  final Widget body;
  final VoidCallback? onClose;
  final List<Widget>? actions;

  const GlassDialog({
    super.key,
    this.title,
    required this.body,
    this.onClose,
    this.actions,
  });

  static const _kRadius = 24.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      constraints: const BoxConstraints(maxWidth: 520),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_kRadius),
        child: Stack(
          children: [
            // Base gradient
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.primaryContainer.withValues(alpha: .97),
                      scheme.primaryContainer.withValues(alpha: .94),
                    ],
                  ),
                ),
              ),
            ),

            // Accent glow
            Positioned(
              top: -55,
              left: -45,
              child: IgnorePointer(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 55, sigmaY: 55),
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.secondary.withValues(alpha: 0.09),
                    ),
                  ),
                ),
              ),
            ),

            // Secondary glow
            Positioned(
              bottom: -45,
              right: -35,
              child: IgnorePointer(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                  child: Container(
                    width: 155,
                    height: 155,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.tertiary.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
            ),

            // Blur + border + content
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                constraints: const BoxConstraints(minWidth: double.infinity),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_kRadius),
                  border: Border.all(
                    color: scheme.onPrimary.withValues(alpha: 0.14),
                    width: 1,
                  ),
                  color: scheme.primaryContainer.withValues(alpha: .5),
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final divider = Divider(
                      color: scheme.onPrimary.withValues(alpha: .1),
                      height: 1,
                      thickness: 1,
                    );
                    final footer = [
                      if (actions?.isNotEmpty ?? false) ...[
                        divider,
                        _ActionsBar(actions: actions!),
                      ],
                    ];
                    final pin =
                        box.maxHeight >=
                        MediaQuery.textScalerOf(context).scale(220);
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (title != null || onClose != null) ...[
                                  _Header(title: title, onClose: onClose),
                                  divider,
                                ],
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: body,
                                  ),
                                ),
                                if (!pin) ...footer,
                              ],
                            ),
                          ),
                        ),
                        if (pin) ...footer,
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String? title;
  final VoidCallback? onClose;

  const _Header({this.title, this.onClose});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (title != null)
            Expanded(
              child: Text(
                title!,
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: 16,
                  fontVariations: const [FontVariation.weight(700)],
                ),
              ),
            ),
          if (title != null && onClose != null) const SizedBox(width: 12),
          if (onClose != null)
            IconButton(
              tooltip: 'Fermer',
              style: IconButton.styleFrom(
                backgroundColor: scheme.onPrimary.withValues(alpha: .07),
                foregroundColor: scheme.onPrimary,
              ),
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded, size: 21),
            ),
        ],
      ),
    );
  }
}

class _ActionsBar extends StatelessWidget {
  final List<Widget> actions;

  const _ActionsBar({required this.actions});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 10,
        runSpacing: 8,
        children: actions,
      ),
    );
  }
}
