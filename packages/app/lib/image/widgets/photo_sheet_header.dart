import 'package:material_ui/material_ui.dart';

class PhotoSheetHeader extends StatelessWidget {
  const PhotoSheetHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.closeLabel = 'Fermer',
    this.showHandle = true,
    this.action,
  });

  final String title;
  final VoidCallback? onClose;
  final String closeLabel;
  final bool showHandle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        if (showHandle) ...[
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 20, right: 12),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 20),
                  ),
                ),
              ),
              ?action,
              IconButton(
                tooltip: closeLabel,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
