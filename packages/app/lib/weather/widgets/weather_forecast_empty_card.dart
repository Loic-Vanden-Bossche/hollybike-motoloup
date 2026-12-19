import 'package:material_ui/material_ui.dart';

class WeatherForecastEmptyCard extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const WeatherForecastEmptyCard({
    super.key,
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.onPrimary.withValues(alpha: .10)),
      ),
      child: Row(
        spacing: 12,
        children: [
          Icon(Icons.cloud_outlined, color: scheme.secondary),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 13),
            ),
          ),
          if (onRetry != null)
            IconButton(
              onPressed: onRetry,
              tooltip: 'Réessayer la météo',
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
    );
  }
}
