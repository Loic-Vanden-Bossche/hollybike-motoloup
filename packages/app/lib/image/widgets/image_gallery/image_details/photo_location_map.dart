import 'package:flutter/services.dart';
import 'package:hollybike/event/widgets/map/event_map_controls.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';
import 'package:material_ui/material_ui.dart';

class PhotoLocationMap extends StatefulWidget {
  const PhotoLocationMap({super.key, required this.photo, required this.title});

  final GeolocatedEventImage photo;
  final String title;

  @override
  State<PhotoLocationMap> createState() => _PhotoLocationMapState();
}

class _PhotoLocationMapState extends State<PhotoLocationMap> {
  final _map = GlobalKey<RideMapState>();
  late final _photos = [widget.photo];
  bool _loading = true;
  bool _failed = false;

  Future<void> _copy() async {
    final point = widget.photo.position;
    var message = 'Coordonnées copiées';
    try {
      await Clipboard.setData(
        ClipboardData(text: '${point.latitude}, ${point.longitude}'),
      );
    } catch (_) {
      message = 'Impossible de copier les coordonnées.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final point = widget.photo.position;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: _failed || !RideMap.supported
                  ? _fallback(theme)
                  : _surface(),
            ),
            ListTile(
              title: Text(
                'Coordonnées GPS',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
              ),
              subtitle: Text(
                '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}',
                style: theme.textTheme.titleSmall,
              ),
              trailing: IconButton(
                tooltip: 'Copier les coordonnées',
                onPressed: _copy,
                icon: const Icon(Icons.copy_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _surface() => MapSurface(
    transition: ModalRoute.of(context)?.animation,
    loading: _loading,
    child: Stack(
      fit: StackFit.expand,
      children: [
        RideMap(
          key: _map,
          event: true,
          fileUrl: null,
          title: widget.title,
          images: _photos,
          onReady: () {
            setState(() => _loading = false);
            _map.currentState?.showPhoto(widget.photo);
            _map.currentState?.panPhoto(widget.photo);
          },
          onFallback: () => setState(() => _failed = true),
        ),
        if (!_loading)
          EventMapControls(
            images: const [],
            isMapFullscreen: true,
            onRequestFullscreen: () {},
            onSelectPhoto: (_) {},
            onRecenter: () => _map.currentState?.panPhoto(widget.photo),
          ),
      ],
    ),
  );

  Widget _fallback(ThemeData theme) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(RideSpacing.section),
      child: Column(
        spacing: RideSpacing.gap,
        children: [
          Icon(
            Icons.location_on_outlined,
            size: 40,
            color: theme.colorScheme.secondary,
          ),
          Text(
            'Carte indisponible',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const Text(
            'Vous pouvez copier les coordonnées de la photo pour retrouver ce lieu.',
            textAlign: TextAlign.center,
          ),
          if (RideMap.supported)
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _loading = true;
                _failed = false;
              }),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Réessayer'),
            ),
        ],
      ),
    ),
  );
}
