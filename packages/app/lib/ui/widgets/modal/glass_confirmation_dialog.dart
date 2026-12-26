/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';

import 'glass_dialog.dart';

Future<bool?> showGlassConfirmationDialog({
  required BuildContext context,
  required String title,
  String? message,
  Widget? content,
  String confirmLabel = 'Confirmer',
  String cancelLabel = 'Annuler',
  bool destructiveConfirm = false,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  bool showCancel = true,
}) {
  assert(
    message != null || content != null,
    'Either message or content must be provided.',
  );

  return showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    useRootNavigator: useRootNavigator,
    builder: (dialogContext) {
      return GlassDialog(
        title: title,
        onClose: () => Navigator.of(dialogContext).pop(false),
        body: content ?? _buildMessage(dialogContext, message!),
        actions: [
          if (showCancel)
            _DialogActionButton(
              label: cancelLabel,
              style: _DialogActionStyle.neutral,
              onTap: () => Navigator.of(dialogContext).pop(false),
            ),
          _DialogActionButton(
            label: confirmLabel,
            style: destructiveConfirm
                ? _DialogActionStyle.destructive
                : _DialogActionStyle.primary,
            onTap: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      );
    },
  );
}

Widget _buildMessage(BuildContext context, String message) {
  final scheme = Theme.of(context).colorScheme;
  return Text(
    message,
    style: TextStyle(
      color: scheme.onPrimary.withValues(alpha: 0.72),
      fontSize: 14,
      fontVariations: const [FontVariation.weight(500)],
    ),
  );
}

enum _DialogActionStyle { neutral, primary, destructive }

class _DialogActionButton extends StatelessWidget {
  final String label;
  final _DialogActionStyle style;
  final VoidCallback onTap;

  const _DialogActionButton({
    required this.label,
    required this.style,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return switch (style) {
      _DialogActionStyle.primary => FilledButton(
        onPressed: onTap,
        child: Text(label),
      ),
      _DialogActionStyle.neutral => TextButton(
        onPressed: onTap,
        child: Text(label),
      ),
      _DialogActionStyle.destructive => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.error,
          side: BorderSide(color: scheme.error.withValues(alpha: .45)),
        ),
        child: Text(label),
      ),
    };
  }
}
