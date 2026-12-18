/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'dart:convert';
import 'dart:developer';

import 'package:auto_route/auto_route.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_map_images/event_map_images_bloc.dart';
import 'package:hollybike/event/bloc/event_map_images/event_map_images_state.dart';
import 'package:hollybike/event/widgets/map/photo_map_marker_manager.dart';
import 'package:hollybike/image/type/geolocated_event_image.dart';
import 'package:hollybike/journey/service/journey_position_manager.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_bloc.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/shared/types/geojson.dart';
import 'package:hollybike/shared/utils/waiter.dart';
import 'package:http/http.dart' as http;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'event_map_controls.dart';
import 'event_map_photo_carousel.dart' show kCarouselTotalHeight;

class JourneyMap extends StatefulWidget {
  final TabController tabController;
  final int eventId;
  final int? stepId;
  final MinimalJourney? journey;
  final String? title;
  final bool showLivePositions;
  final bool isMapFullscreen;
  final VoidCallback onRequestFullscreen;
  final void Function() onMapLoaded;
  final void Function()? onMapInteractionStart;

  const JourneyMap({
    super.key,
    required this.tabController,
    required this.eventId,
    this.stepId,
    required this.journey,
    this.title,
    this.showLivePositions = true,
    required this.isMapFullscreen,
    required this.onRequestFullscreen,
    required this.onMapLoaded,
    this.onMapInteractionStart,
  });

  @override
  State<JourneyMap> createState() => _JourneyMapState();
}

class _JourneyMapState extends State<JourneyMap> {
  static const _heatmapSourceId = 'photos-heatmap-source';
  static const _heatmapLayerId = 'photos-heatmap-layer';

  MapboxMap? _map;
  GeoJsonSource? _heatmapSource;
  PhotoMapMarkerManager? _markerManager;
  GeoJSON? _trackBounds;
  StreamSubscription<UserPositionsState>? _positionsSubscription;

  final _ride = GlobalKey<RideMapState>();
  bool _native = !RideMap.supported;
  bool _mapLoading = true;
  bool _pointerDown = false;
  bool _interactionDispatched = false;

  bool? _day;

  @override
  void dispose() {
    _markerManager?.hide();
    _positionsSubscription?.cancel();
    super.dispose();
  }

  // ── Map creation ───────────────────────────────────────────────────────────

  Future<(String, GeoJSON)> _getGeoJsonData(String fileUrl) async {
    final response = await http.get(Uri.parse(fileUrl));
    final raw = response.body;
    return (raw, await compute(GeoJSON.fromJsonString, raw));
  }

  void _onMapCreated(MapboxMap map) {
    if (!mounted) return;
    _map = map;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final file = widget.journey?.file;

    waitConcurrently(
          map.loadStyleURI(
            isDark
                ? 'mapbox://styles/mapbox/navigation-night-v1'
                : 'mapbox://styles/mapbox/navigation-day-v1',
          ),
          file == null ? Future.value(null) : _getGeoJsonData(file),
        )
        .then((values) async {
          if (!mounted) return;
          final (_, track) = values;
          _trackBounds = track?.$2;
          final userPositionsBloc = context.read<UserPositionsBloc>();

          await Future.wait([
            if (track != null) _addTrack(map, track.$1),
            map.setLights(
              AmbientLight(id: 'ambient-light', intensity: isDark ? 0.5 : 1),
              DirectionalLight(
                castShadows: true,
                shadowIntensity: 1,
                id: 'directional-light',
                intensity: isDark ? 0.5 : 1,
                color: 0XFFEC9F53,
                direction: [0, 90],
              ),
            ),
            _initHeatmap(map),
            _initPhotoMarker(map),
          ]);
          if (!mounted) return;
          if (widget.showLivePositions) {
            final points = await map.annotations.createPointAnnotationManager();
            if (!mounted) return;
            final manager = JourneyPositionManager(
              pointManager: points,
              context: context,
            );
            manager.updatePositions(userPositionsBloc.state.userPositions);
            _positionsSubscription = userPositionsBloc.stream.listen((state) {
              if (!mounted) return;
              manager.updatePositions(state.userPositions);
              if (!_mapLoading) _frameMap(map, updateBoundsOnly: true);
            });
          }

          final images = _images;
          await Future.wait([
            _frameMap(map),
            if (images.isNotEmpty) _updateHeatmap(images),
          ]);
          if (!mounted) return;
          setState(() => _mapLoading = false);
          widget.onMapLoaded();
          // Photos can arrive during the native camera call.
          if (!identical(images, _images)) _photosChanged();
        })
        .catchError((error) {
          if (!mounted) return;
          if (kDebugMode) print('Error loading map: $error');
          setState(() => _mapLoading = false);
        });
  }

  Future<void> _addTrack(MapboxMap map, String raw) async {
    await map.addSource(GeoJsonSource(id: 'tracks', data: raw));
    if (!mounted) return;
    await map.addLayer(
      LineLayer(
        id: 'tracks-layer',
        sourceId: 'tracks',
        lineJoin: LineJoin.ROUND,
        lineCap: LineCap.ROUND,
        lineColor: 0xFF3457D5,
        lineWidth: 5,
        lineEmissiveStrength: 1,
      ),
      LayerPosition(above: 'traffic-bridge-road-link-navigation'),
    );
  }

  List<GeolocatedEventImage> get _images {
    final state = context.read<EventMapImagesBloc>().state;
    return state is EventMapImagesLoaded ? state.images : const [];
  }

  void _photosChanged() {
    final map = _map;
    if (map == null || _mapLoading) return;
    _updateHeatmap(_images);
    _frameMap(map, animate: true);
  }

  Future<void> _frameMap(
    MapboxMap map, {
    bool updateBoundsOnly = false,
    bool animate = false,
  }) async {
    final images = _images;
    final coordinates = [
      if (widget.showLivePositions)
        for (final p in context.read<UserPositionsBloc>().state.userPositions)
          Coordinate(longitude: p.longitude, latitude: p.latitude),
      for (final image in images)
        Coordinate(
          longitude: image.position.longitude,
          latitude: image.position.latitude,
        ),
    ];
    if (_trackBounds == null && coordinates.isEmpty) return;
    final bbox =
        _trackBounds?.dynamicBBox(extraValues: coordinates) ??
        GeoJSON.calculateBbox(coordinates);
    final bounds = CoordinateBounds(
      southwest: Point(coordinates: Position(bbox[0], bbox[1])),
      northeast: Point(coordinates: Position(bbox[2], bbox[3])),
      infiniteBounds: false,
    );

    await map.setBounds(CameraBoundsOptions(bounds: bounds));
    if (updateBoundsOnly || !mounted) return;
    final padding = images.isEmpty ? 0.0 : 40.0;
    final options = await map.cameraForCoordinateBounds(
      bounds,
      MbxEdgeInsets(
        top: padding,
        left: padding,
        right: padding,
        bottom: images.isEmpty ? 0 : kCarouselTotalHeight + padding,
      ),
      null,
      images.isEmpty ? 30 : null,
      null,
      null,
    );
    if (!mounted) return;
    if (images.isEmpty && options.zoom != null) {
      options.zoom = options.zoom! + .9;
    }
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      await map.easeTo(options, MapAnimationOptions(duration: 220));
    } else {
      await map.setCamera(options);
    }
  }

  Future<void> _panCameraTo(GeolocatedEventImage image) async {
    if (!_native) {
      await _ride.currentState?.panPhoto(image);
      return;
    }
    final map = _map;
    if (!mounted || map == null) return;

    await map.easeTo(
      CameraOptions(
        center: Point(
          coordinates: Position(
            image.position.longitude,
            image.position.latitude,
          ),
        ),
        zoom: 14,
        padding: MbxEdgeInsets(
          top: 0,
          left: 0,
          right: 0,
          bottom: kCarouselTotalHeight + 16,
        ),
      ),
      MapAnimationOptions(
        duration: MediaQuery.disableAnimationsOf(context) ? 0 : 280,
      ),
    );
  }

  // ── Heatmap ────────────────────────────────────────────────────────────────

  Future<void> _initHeatmap(MapboxMap map) async {
    try {
      await map.addSource(
        GeoJsonSource(id: _heatmapSourceId, data: _emptyGeoJson),
      );

      await map.addLayer(
        HeatmapLayer(id: _heatmapLayerId, sourceId: _heatmapSourceId),
      );

      // Color ramp: transparent → teal → warm yellow → orange
      await map.setStyleLayerProperty(
        _heatmapLayerId,
        'heatmap-color',
        jsonEncode([
          'interpolate',
          ['linear'],
          ['heatmap-density'],
          0,
          'rgba(0,0,0,0)',
          0.15,
          'rgba(148,226,213,0.5)',
          0.4,
          'rgba(148,226,213,1)',
          0.7,
          'rgba(255,210,80,1)',
          1.0,
          'rgba(255,130,70,1)',
        ]),
      );

      // Radius grows with zoom
      await map.setStyleLayerProperty(
        _heatmapLayerId,
        'heatmap-radius',
        jsonEncode([
          'interpolate',
          ['linear'],
          ['zoom'],
          5,
          14,
          10,
          28,
          14,
          40,
        ]),
      );

      // Fade out heatmap as you zoom in (individual pins take over)
      await map.setStyleLayerProperty(
        _heatmapLayerId,
        'heatmap-opacity',
        jsonEncode([
          'interpolate',
          ['linear'],
          ['zoom'],
          8,
          0.9,
          13,
          0.6,
          15,
          0.0,
        ]),
      );

      await map.setStyleLayerProperty(
        _heatmapLayerId,
        'heatmap-intensity',
        1.2,
      );

      _heatmapSource = await map.getSource(_heatmapSourceId) as GeoJsonSource?;
    } catch (e) {
      log('Error initialising heatmap', error: e);
    }
  }

  Future<void> _updateHeatmap(List<GeolocatedEventImage> images) async {
    final source = _heatmapSource;
    if (source == null) return;
    try {
      await source.updateGeoJSON(_buildHeatmapGeoJson(images));
    } catch (e) {
      log('Error updating heatmap', error: e);
    }
  }

  static String _buildHeatmapGeoJson(List<GeolocatedEventImage> images) {
    final features = images
        .map(
          (img) => {
            'type': 'Feature',
            'geometry': {
              'type': 'Point',
              'coordinates': [img.position.longitude, img.position.latitude],
            },
            'properties': <String, dynamic>{},
          },
        )
        .toList();

    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  static const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';

  // ── Photo marker ───────────────────────────────────────────────────────────

  Future<void> _initPhotoMarker(MapboxMap map) async {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    final pointManager = await map.annotations.createPointAnnotationManager();
    final manager = PhotoMapMarkerManager(
      pointManager: pointManager,
      borderColor: scheme.secondary,
    );
    await manager.init();
    if (!mounted) return;
    _markerManager = manager;
  }

  Future<void> _showMarkerFor(GeolocatedEventImage image) async {
    if (!_native) {
      await _ride.currentState?.showPhoto(image);
      return;
    }
    await _markerManager?.showAt(image);
  }

  Future<void> _preloadFuel() async {
    if (!widget.showLivePositions) return;
    final raw = await _ride.currentState?.preparedTrack;
    if (!mounted || raw == null) return;
    final centers = FuelRepository.samples(jsonDecode(raw)['points'] as List);
    if (centers.isEmpty) return;
    final repository = FuelRepository(context.read<DioClient>());
    await repository.catalog(centers);
    repository.close();
  }

  void _selectPhoto(GeolocatedEventImage? image) {
    if (image == null) {
      _ride.currentState?.showPhoto(null);
      _markerManager?.hide();
      return;
    }
    _showMarkerFor(image);
    _panCameraTo(image);
  }

  Widget _mapWithControls(BuildContext context) {
    final file = widget.journey?.file;
    final title =
        widget.title ?? widget.journey?.readablePartialLocation ?? 'Itinéraire';
    final images = _images;
    final day = _day ?? Theme.of(context).brightness == Brightness.light;
    return Theme(
      data: day ? HollyTheme.light : HollyTheme.dark,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_native)
            MapWidget(
              gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                Factory<OneSequenceGestureRecognizer>(
                  EagerGestureRecognizer.new,
                ),
              },
              key: const ValueKey('mapWidget'),
              onMapCreated: _onMapCreated,
            )
          else
            RideMap(
              key: _ride,
              fileUrl: file,
              title: title,
              event: true,
              images: images,
              positions: widget.showLivePositions
                  ? context.read<UserPositionsBloc>()
                  : null,
              onReady: () {
                setState(() => _mapLoading = false);
                widget.onMapLoaded();
                unawaited(_preloadFuel());
              },
              onFallback: () => setState(() {
                _native = true;
                _day = null;
                _mapLoading = true;
              }),
            ),
          Positioned.fill(
            child: EventMapControls(
              images: images,
              isMapFullscreen: widget.isMapFullscreen,
              onRequestFullscreen: widget.onRequestFullscreen,
              onSelectPhoto: _selectPhoto,
              onReplay: file == null || _native
                  ? null
                  : () => context.router.push(
                      UserJourneyMapRoute(
                        fileUrl: file,
                        title: title,
                        eventId: widget.eventId,
                        stepId: widget.stepId,
                      ),
                    ),
              onToggleTheme: _native ? null : () => setState(() => _day = !day),
              onRecenter: _native ? null : () => _ride.currentState?.recenter(),
              fuel: RideMap.supported
                  ? FuelButton(
                      fileUrl: file,
                      title: title,
                      track: () =>
                          _ride.currentState?.preparedTrack ?? Future.value(),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return BlocListener<EventMapImagesBloc, EventMapImagesState>(
      listener: (context, state) {
        if (state is EventMapImagesLoaded) _photosChanged();
      },
      child: MapSurface(
        transition: widget.tabController.animation,
        target: widget.tabController.length - 1.0,
        loading: _mapLoading,
        child: Listener(
          onPointerDown: (_) {
            _pointerDown = true;
            _interactionDispatched = false;
          },
          onPointerMove: (_) {
            if (_pointerDown && !_interactionDispatched) {
              _interactionDispatched = true;
              widget.onMapInteractionStart?.call();
            }
          },
          onPointerUp: (_) {
            _pointerDown = false;
            _interactionDispatched = false;
          },
          onPointerCancel: (_) {
            _pointerDown = false;
            _interactionDispatched = false;
          },
          child: _mapWithControls(context),
        ),
      ),
    );
  }
}
