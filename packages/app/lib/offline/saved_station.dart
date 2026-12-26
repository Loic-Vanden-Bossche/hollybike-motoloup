import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'tiles.dart';

class SavedStation extends StatelessWidget {
  final Json data;
  final VoidCallback? locate;
  final String? distance;

  const SavedStation({
    super.key,
    required this.data,
    this.locate,
    this.distance,
  });

  @override
  Widget build(BuildContext context) {
    final e = data;
    final c = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final prices = e['fuels'] as Map;
    final dates = DateFormat('dd/MM/yyyy · HH:mm');
    final priceFormat = NumberFormat('0.000', 'fr_FR');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: distance != null ? c.surface : c.primaryContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.outlineVariant.withValues(alpha: .48)),
        ),
        child: InkWell(
          onTap: locate,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  [if (e['brand'] != null) e['brand'], e['ville']].join(' · '),
                  style: theme.textTheme.titleMedium,
                ),
                if (distance != null)
                  Text(
                    distance!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: c.secondary,
                    ),
                  ),
                Text(e['adresse'], style: theme.textTheme.bodySmall),
                const Divider(height: 10),
                if (prices.isEmpty) const Text('Aucun prix enregistré.'),
                for (final price in prices.entries)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        '${price.key} · ${priceFormat.format(price.value['price'])} €/L',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        dates.format(
                          DateTime.fromMillisecondsSinceEpoch(
                            price.value['updated'],
                          ),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                if (locate != null)
                  Row(
                    spacing: 6,
                    children: [
                      Icon(
                        Icons.map_outlined,
                        color: theme.colorScheme.secondary,
                        size: 18,
                      ),
                      Expanded(
                        child: Text(
                          'Situer sur la carte',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
