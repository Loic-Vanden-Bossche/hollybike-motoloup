import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'photo_location_map.dart';

class ImageGalleryDetailsPosition extends StatelessWidget {
  const ImageGalleryDetailsPosition({super.key, required this.photo});

  final GeolocatedEventImage photo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final point = photo.position;
    final places =
        [
              point.placeName,
              point.cityName,
              point.countyName ?? point.stateName,
              point.countryName,
            ]
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toSet();
    final title = places.firstOrNull ?? 'Lieu de la photo';
    final subtitle = places.isEmpty
        ? '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}'
        : places.skip(1).take(2).join(' · ');
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 16)),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onPrimaryContainer,
            ),
          ),
        ],
        const SizedBox(height: 7),
        _mapLink(theme),
      ],
    );
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(child: RideBackdrop()),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                PageRouteBuilder<void>(
                  pageBuilder: (_, _, _) =>
                      PhotoLocationMap(photo: photo, title: title),
                  transitionsBuilder: mapTransition,
                  transitionDuration: const Duration(milliseconds: 240),
                  reverseTransitionDuration: const Duration(milliseconds: 180),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      color: colors.actionInk,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: text),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mapLink(ThemeData theme) {
    final colors = theme.colorScheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 4,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                'Voir sur la carte',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.secondary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.open_in_full_rounded, size: 15, color: colors.secondary),
          ],
        ),
        if (photo.position.altitude case final altitude? when altitude.isFinite)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.landscape_outlined,
                size: 17,
                color: colors.onPrimaryContainer,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '${NumberFormat.decimalPattern('fr_FR').format(altitude.round())} m',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
