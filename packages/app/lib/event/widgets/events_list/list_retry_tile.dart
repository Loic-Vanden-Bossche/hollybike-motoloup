import 'package:material_ui/material_ui.dart';

import '../event_workspace.dart';

/// Retry a single failed list request without covering the other rows.
class ListRetryTile extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const ListRetryTile({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Semantics(
        liveRegion: true,
        button: true,
        enabled: onRetry != null,
        child: EventPanel(
          padding: EdgeInsets.zero,
          child: InkWell(
            onTap: onRetry,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    color: c.onPrimaryContainer,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(message, style: theme.textTheme.titleSmall),
                        Text(
                          'Réessayer',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: c.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.refresh_rounded, color: c.secondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
