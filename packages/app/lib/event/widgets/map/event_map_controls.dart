import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'event_map_photo_carousel.dart';

/// Both rows share the map card's coordinates, independently of WebView insets.
class EventMapControls extends StatefulWidget {
  const EventMapControls({
    super.key,
    required this.images,
    required this.isMapFullscreen,
    required this.onRequestFullscreen,
    required this.onSelectPhoto,
    this.onReplay,
    this.onRide,
    this.onToggleTheme,
    this.onRecenter,
    this.fuel,
    this.onTools,
  });

  final List<GeolocatedEventImage> images;
  final bool isMapFullscreen;
  final VoidCallback onRequestFullscreen;
  final ValueChanged<GeolocatedEventImage?> onSelectPhoto;
  final VoidCallback? onReplay;
  final VoidCallback? onRide;
  final VoidCallback? onToggleTheme;
  final VoidCallback? onRecenter;
  final Widget? fuel;
  final VoidCallback? onTools;

  @override
  State<EventMapControls> createState() => _EventMapControlsState();
}

class _EventMapControlsState extends State<EventMapControls> {
  bool _expanded = false;
  bool _pending = false;
  int _index = 0;

  void _select(int index) {
    if (!_expanded || index >= widget.images.length) return;
    _index = index;
    widget.onSelectPhoto(widget.images[index]);
  }

  void _expand(bool value) {
    _expanded = value;
    _pending = false;
    widget.onSelectPhoto(value ? widget.images[_index] : null);
  }

  @override
  void didUpdateWidget(EventMapControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.images.isEmpty || _index >= widget.images.length) {
      _index = 0;
      if (_expanded || _pending) _expand(false);
    } else if (oldWidget.isMapFullscreen && !widget.isMapFullscreen) {
      if (_expanded) _expand(false);
    } else if (_pending && widget.isMapFullscreen) {
      _expand(true);
    }
  }

  void _togglePhotos() {
    if (!widget.isMapFullscreen && !_expanded) {
      _pending = true;
      widget.onRequestFullscreen();
      return;
    }
    setState(() => _expand(!_expanded));
  }

  static const _controlSize = 48.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final embedded = widget.onRecenter != null;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return LayoutBuilder(
      builder: (context, box) {
        final inset = box.maxWidth < 340 || box.maxHeight < 300
            ? RideSpacing.gap
            : RideSpacing.inset;
        final singleRow = box.maxWidth >= 500 && box.maxHeight < 260;
        final footer = embedded ? RideSpacing.small : 36.0;
        // Leave space for both rows, the credits (up to two lines) and the
        // gutters around the photos. The buttons never move during expansion.
        final credits = embedded ? 36.0 : 0.0;
        final available =
            box.maxHeight -
            inset -
            (singleRow ? 1 : 2) * _controlSize -
            footer -
            credits -
            2 * RideSpacing.gap;
        final cardHeight = available.clamp(0.0, kCarouselCardHeight);
        return Stack(
          children: [
            Positioned(
              top: inset,
              left: inset,
              right: inset,
              height: _controlSize,
              child: singleRow
                  ? Row(
                      children: [
                        Expanded(child: _topRow(scheme)),
                        const SizedBox(width: RideSpacing.small),
                        Expanded(child: _bottomRow(context, scheme, duration)),
                      ],
                    )
                  : _topRow(scheme),
            ),
            Positioned(
              left: inset,
              right: inset,
              bottom: footer,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: duration,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: _revealPhotos,
                    child: !_expanded || cardHeight == 0
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(
                              bottom: RideSpacing.gap,
                            ),
                            child: EventMapPhotoCarousel(
                              images: widget.images,
                              height: cardHeight,
                              initialPage: _index,
                              onPageChanged: _select,
                            ),
                          ),
                  ),
                  if (!singleRow)
                    SizedBox(
                      height: _controlSize,
                      child: _bottomRow(context, scheme, duration),
                    ),
                  if (embedded)
                    Padding(
                      padding: const EdgeInsets.only(top: RideSpacing.small),
                      child: GestureDetector(
                        onTap: () => _sources(context),
                        child: Text(
                          'OpenFreeMap · © OpenMapTiles · ©\u00a0OpenStreetMap · Mapzen',
                          textAlign: TextAlign.center,
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.15),
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.2,
                            color: scheme.onPrimary,
                            shadows: [
                              Shadow(blurRadius: 4, color: scheme.primary),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static Widget _revealPhotos(Widget child, Animation<double> animation) {
    return SizeTransition(
      sizeFactor: animation,
      alignment: Alignment.bottomCenter,
      child: FadeTransition(opacity: animation, child: child),
    );
  }

  Widget _action(
    ColorScheme scheme,
    String label,
    IconData icon,
    VoidCallback callback,
  ) {
    return SizedBox.square(
      dimension: _controlSize,
      child: IconButton.filled(
        tooltip: label,
        onPressed: callback,
        style: IconButton.styleFrom(
          foregroundColor: scheme.onPrimary,
          backgroundColor: scheme.primaryContainer.withValues(alpha: .96),
          side: BorderSide(color: scheme.onPrimary.withValues(alpha: .16)),
        ),
        icon: Icon(icon, size: 22),
      ),
    );
  }

  Widget _topRow(ColorScheme scheme) {
    final light = scheme.brightness == Brightness.light;
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: widget.onReplay == null && widget.onRide == null
                ? null
                : TextButton.icon(
                    onPressed: widget.onRide ?? widget.onReplay,
                    icon: Icon(
                      widget.onRide == null
                          ? Icons.play_arrow_rounded
                          : Icons.navigation_rounded,
                      size: 20,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(widget.onRide == null ? 'Relire' : 'Ride'),
                    ),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(100, _controlSize),
                      foregroundColor: scheme.secondary,
                      backgroundColor: scheme.primaryContainer.withValues(
                        alpha: .96,
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.onRide == null ? 14 : 6,
                      ),
                      side: BorderSide(
                        color: scheme.secondary.withValues(alpha: .3),
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(width: RideSpacing.small),
        if (widget.onRide != null && widget.onReplay != null) ...[
          _action(scheme, 'Relire', Icons.play_arrow_rounded, widget.onReplay!),
          const SizedBox(width: RideSpacing.small),
        ],
        if (widget.fuel != null)
          SizedBox.square(dimension: _controlSize, child: widget.fuel),
        if (widget.onToggleTheme != null) ...[
          const SizedBox(width: RideSpacing.small),
          _action(
            scheme,
            light ? 'Passer en mode sombre' : 'Passer en mode clair',
            light ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            widget.onToggleTheme!,
          ),
        ],
      ],
    );
  }

  Widget _bottomRow(
    BuildContext context,
    ColorScheme scheme,
    Duration duration,
  ) {
    return Row(
      children: [
        if (widget.onRecenter != null) ...[
          _action(
            scheme,
            'Sources de la carte',
            Icons.info_outline_rounded,
            () => _sources(context),
          ),
          const SizedBox(width: RideSpacing.small),
        ],
        if (widget.onTools != null) ...[
          _action(
            scheme,
            'Outils de la sortie',
            Icons.layers_outlined,
            widget.onTools!,
          ),
          const SizedBox(width: RideSpacing.small),
        ],
        Expanded(
          child: widget.images.isEmpty
              ? const SizedBox.shrink()
              : _photoToggle(scheme, duration),
        ),
        if (widget.onRecenter != null) ...[
          const SizedBox(width: RideSpacing.small),
          _action(scheme, 'Recentrer la carte', Icons.my_location_rounded, () {
            if (_expanded) setState(() => _expand(false));
            widget.onRecenter!();
          }),
        ],
      ],
    );
  }

  Widget _photoToggle(ColorScheme scheme, Duration duration) {
    final count = widget.images.length;
    final photos = '$count photo${count > 1 ? 's' : ''}';
    return Semantics(
      expanded: _expanded,
      child: TextButton(
        onPressed: _togglePhotos,
        style: TextButton.styleFrom(
          backgroundColor: scheme.primaryContainer.withValues(alpha: .96),
          foregroundColor: scheme.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: RideSpacing.small),
          minimumSize: const Size(0, _controlSize),
          side: BorderSide(color: scheme.onPrimary.withValues(alpha: .16)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.photo_library_rounded,
              size: 18,
              color: scheme.secondary,
            ),
            const SizedBox(width: RideSpacing.small),
            Flexible(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final font = MediaQuery.textScalerOf(context).scale(14);
                  final compact = bounds.maxWidth < font * 5;
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      compact ? '$count' : photos,
                      semanticsLabel: photos,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: RideSpacing.small),
            AnimatedRotation(
              turns: _expanded ? .5 : 0,
              duration: duration,
              curve: Curves.easeInOutCubic,
              child: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  void _sources(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(RideSpacing.inset),
        title: const Text('Sources de la carte'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Carte MapLibre GL JS'),
            for (final (label, url) in const [
              ('OpenFreeMap', 'https://openfreemap.org/'),
              ('© OpenMapTiles', 'https://openmaptiles.org/'),
              (
                '© contributeurs OpenStreetMap',
                'https://www.openstreetmap.org/copyright',
              ),
            ])
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(url),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(label),
              ),
            const Text(
              'Relief Mapzen via AWS. Données européennes Copernicus, financées par l’Union européenne (EU-DEM). Données GMTED2010 et SRTM fournies par l’U.S. Geological Survey.',
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fermer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
