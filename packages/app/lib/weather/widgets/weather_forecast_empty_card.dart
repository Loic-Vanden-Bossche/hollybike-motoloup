import 'package:material_ui/material_ui.dart';

class WeatherForecastEmptyCard extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  final bool loading;
  const WeatherForecastEmptyCard({
    super.key,
    required this.message,
    this.onRetry,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: Row(
        spacing: 12,
        children: [
          if (loading)
            SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.secondary,
              ),
            )
          else
            Icon(
              onRetry == null
                  ? Icons.calendar_month_outlined
                  : Icons.cloud_off_outlined,
              color: scheme.secondary,
            ),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 14),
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
