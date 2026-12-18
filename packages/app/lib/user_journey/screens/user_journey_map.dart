/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:developer';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:auto_route/auto_route.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/shared/utils/waiter.dart';
import 'package:hollybike/shared/widgets/bar/top_bar.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_action_icon.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_title.dart';
import 'package:hollybike/shared/widgets/hud/hud.dart';
import 'package:http/http.dart' as http;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'user_journey_map/models/user_journey_metric_layer.dart';
import 'user_journey_map/user_journey_map_metric_building.dart';

part 'user_journey_map/widgets/user_journey_map_metric_picker.dart';
part 'user_journey_map/widgets/user_journey_map_metric_legend.dart';

@RoutePage()
class UserJourneyMapScreen extends StatefulWidget {
  final String fileUrl;
  final String title;
  final int? eventId;
  final int? stepId;
  final int? journeyId;

  const UserJourneyMapScreen({
    super.key,
    required this.fileUrl,
    required this.title,
    this.eventId,
    this.stepId,
    this.journeyId,
  });

  @override
  State<UserJourneyMapScreen> createState() => _UserJourneyMapScreenState();
}

class _UserJourneyMapScreenState extends State<UserJourneyMapScreen> {
  static const _topOverlayOffset = 62.0;
  static const _metricSourceId = 'track-metric-source';
  static const _metricLayerId = 'track-metric-layer';
  static const _trackBuilder = JourneyTrackBuilder();

  final _ride = GlobalKey<RideMapState>();
  bool _viewerOpen = false;
  bool _mapLoading = true;
  bool _native = !RideMap.supported;
  bool _mapError = false;
  MapboxMap? _map;
  PointAnnotationManager? _cursorAnnotationManager;
  PointAnnotation? _cursorAnnotation;
  Uint8List? _cursorMarkerImage;
  List<JourneyMetricLayer> _metricLayers = const [];
  List<List<double>> _trackCoordinates = const [];
  int? _selectedChartPointIndex;
  String? _selectedMetricKey;
  bool _metricsExpanded = true;
  int _chartSelectionRequestId = 0;

  @override
  Widget build(BuildContext context) {
    if (!_native) {
      return PopScope(
        canPop: !_viewerOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _viewerOpen) _ride.currentState?.closeViewer();
        },
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MapSurface(
                  transition: ModalRoute.of(context)?.animation,
                  loading: _mapLoading,
                  loadingLabel: 'Chargement du tracé…',
                  child: RideMap(
                    key: _ride,
                    onViewerChanged: (open) =>
                        setState(() => _viewerOpen = open),
                    fileUrl: widget.fileUrl,
                    title: widget.title,
                    eventId: widget.eventId,
                    stepId: widget.stepId,
                    journeyId: widget.journeyId,
                    onReady: () => setState(() => _mapLoading = false),
                    onFallback: () => setState(() {
                      _native = true;
                      _mapLoading = true;
                    }),
                  ),
                ),
                if (!_viewerOpen)
                  Positioned(
                    left: RideSpacing.inset,
                    top: RideSpacing.inset,
                    width: 48,
                    height: 48,
                    child: Semantics(
                      label: 'Retour',
                      button: true,
                      child: TopBarActionIcon(
                        icon: Icons.arrow_back,
                        onPressed: () => context.router.maybePop(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Hud(
      appBar: TopBar(
        prefix: TopBarActionIcon(
          icon: Icons.arrow_back,
          onPressed: () => context.router.maybePop(),
        ),
        title: TopBarTitle(widget.title),
      ),
      body: SizedBox(
        child: Builder(
          builder: (context) {
            if (_mapError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: EmptyStatePlaceholder(
                    icon: Icons.map_outlined,
                    title: 'Carte indisponible',
                    subtitle: 'Impossible de charger le tracé pour le moment.',
                    actionLabel: 'Retour',
                    actionIcon: Icons.arrow_back_rounded,
                    onAction: () => context.router.maybePop(),
                  ),
                ),
              );
            }

            return Stack(
              children: <Widget>[
                MapSurface(
                  transition: ModalRoute.of(context)?.animation,
                  loading: _mapLoading,
                  loadingLabel: 'Chargement du tracé…',
                  child: MapWidget(
                    gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                      Factory<OneSequenceGestureRecognizer>(
                        () => EagerGestureRecognizer(),
                      ),
                    },
                    key: const ValueKey("mapWidget"),
                    onMapCreated: _onMapCreated,
                  ),
                ),
                if (!_mapLoading && _metricLayers.isNotEmpty) ...[
                  Positioned(
                    left: RideSpacing.inset,
                    right: RideSpacing.inset,
                    bottom: 0,
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.only(bottom: 24),
                      child: _MetricLegend(
                        metric: _selectedMetric,
                        metrics: _metricLayers,
                        selectedMetricKey: _selectedMetricKey,
                        onMetricChanged: _setSelectedMetric,
                        isExpanded: _metricsExpanded,
                        onToggleExpanded: _toggleMetricsExpanded,
                        selectedChartPointIndex: _selectedChartPointIndex,
                        onChartPointSelected: _setSelectedChartPointIndex,
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  JourneyMetricLayer? get _selectedMetric {
    final selectedMetricKey = _selectedMetricKey;
    if (selectedMetricKey == null) {
      return null;
    }

    for (final metric in _metricLayers) {
      if (metric.key == selectedMetricKey) {
        return metric;
      }
    }

    return null;
  }

  void _onMapCreated(MapboxMap map) {
    if (!mounted) return;
    _map = map;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    waitConcurrently(
          map.loadStyleURI(
            isDark
                ? "mapbox://styles/mapbox/navigation-night-v1"
                : "mapbox://styles/mapbox/navigation-day-v1",
          ),
          _getGeoJsonData(widget.fileUrl)
              .then((raw) => compute(_trackBuilder.parse, raw)),
        )
        .then((values) async {
          if (!mounted) return;
          final (_, track) = values;
          final coordinates = track.coordinates;
          final metrics = track.metrics;
          final labelLayerId = await _resolveFirstTextSymbolLayerId(map);
          if (!mounted) return;
          final buildingLayerPosition = _layerPositionBelow(labelLayerId);
          final initialMetric = metrics.isEmpty
              ? null
              : metrics.firstWhere(
                  (metric) => metric.key == 'speed',
                  orElse: () => metrics.first,
                );

          await Future.wait([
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
            map.addLayer(
              FillExtrusionLayer(
                id: '3d-buildings',
                sourceId: 'composite',
                sourceLayer: 'building',
                fillExtrusionColor: 0xFF515E72,
                fillExtrusionOpacity: 0.8,
                fillExtrusionHeightExpression: [
                  "interpolate",
                  ["linear"],
                  ["zoom"],
                  15,
                  0,
                  15.05,
                  ["get", "height"],
                ],
                fillExtrusionBaseExpression: [
                  "interpolate",
                  ["linear"],
                  ["zoom"],
                  15,
                  0,
                  15.05,
                  ["get", "min_height"],
                ],
              ),
              buildingLayerPosition,
            ),
            map.addSource(
              GeoJsonSource(
                id: _metricSourceId,
                data: track.source,
                tolerance: 0,
                lineMetrics: true,
              ),
            ),
          ]);
          if (!mounted) return;
          await map.addLayer(
            LineLayer(
              id: _metricLayerId,
              sourceId: _metricSourceId,
              lineJoin: LineJoin.ROUND,
              lineCap: LineCap.ROUND,
              lineWidth: 6,
              lineEmissiveStrength: 1,
              lineGradientExpression:
                  initialMetric?.gradientExpression ??
                  _trackBuilder.baseGradient(),
            ),
            _layerPositionBelow(labelLayerId),
          );
          if (!mounted) return;
          if (initialMetric != null) {
            _cursorAnnotationManager = await map.annotations
                .createPointAnnotationManager(below: labelLayerId);
            if (!mounted) return;
            _cursorMarkerImage = await _buildCursorMarkerImage(primaryColor);
            if (!mounted) return;
            await _cursorAnnotationManager!.setIconAllowOverlap(true);
            await _cursorAnnotationManager!.setIconIgnorePlacement(true);
          }
          if (!mounted) return;
          final bbox = track.bounds;
          final bounds = CoordinateBounds(
            southwest: Point(coordinates: Position(bbox[0], bbox[1])),
            northeast: Point(coordinates: Position(bbox[2], bbox[3])),
            infiniteBounds: false,
          );

          final cameraOptions = await map.cameraForCoordinateBounds(
            bounds,
            MbxEdgeInsets(top: 25, left: 50, right: 50, bottom: 75),
            null,
            30,
            null,
            null,
          );

          final cameraBounds = await map.coordinateBoundsForCamera(
            cameraOptions,
          );

          if (!mounted) return;
          await map.setBounds(CameraBoundsOptions(bounds: cameraBounds));
          if (!mounted) return;
          if (cameraOptions.zoom != null) {
            cameraOptions.zoom = cameraOptions.zoom! + .9;
          }
          await map.setCamera(cameraOptions);
          if (!mounted) return;
          setState(() {
            _metricLayers = metrics;
            _trackCoordinates = coordinates;
            _selectedMetricKey = initialMetric?.key;
            _mapLoading = false;
          });
        })
        .catchError((e) {
          log('Error while loading map', error: e);
          if (!mounted) {
            return;
          }
          setState(() {
            _mapError = true;
          });
        });
  }

  Future<String?> _resolveFirstTextSymbolLayerId(MapboxMap map) async {
    final layers = await map.getStyleLayers();

    for (final layer in layers) {
      if (layer == null || layer.type != 'symbol') {
        continue;
      }

      try {
        final textField = await map.getStyleLayerProperty(
          layer.id,
          'text-field',
        );
        if (textField.value != null) {
          return layer.id;
        }
      } catch (_) {
        continue;
      }
    }

    return null;
  }

  LayerPosition _layerPositionBelow(String? layerId) {
    if (layerId != null) {
      return LayerPosition(below: layerId);
    }

    return LayerPosition();
  }

  Future<String> _getGeoJsonData(String fileUrl) async {
    final response = await http.get(Uri.parse(fileUrl));
    return response.body;
  }

  Future<void> _setSelectedMetric(String? metricKey) async {
    if (_selectedMetricKey == metricKey) {
      return;
    }

    final metric = _metricLayers.cast<JourneyMetricLayer?>().firstWhere(
      (item) => item?.key == metricKey,
      orElse: () => null,
    );

    if (_map == null || _trackCoordinates.length < 2) {
      return;
    }

    // Geometry never changes when switching metrics, only its paint.
    await _map!.setStyleLayerProperty(
      _metricLayerId,
      'line-gradient',
      metric?.gradientExpression ?? _trackBuilder.baseGradient(),
    );
    if (!mounted) return;
    await _setSelectedChartPointIndex(null);

    if (!mounted) {
      return;
    }

    setState(() {
      _selectedMetricKey = metricKey;
      if (metricKey == null) {
        _metricsExpanded = false;
      }
    });
  }

  void _toggleMetricsExpanded() {
    if (!mounted) {
      return;
    }

    setState(() {
      _metricsExpanded = !_metricsExpanded;
    });
  }

  Future<void> _setSelectedChartPointIndex(int? chartPointIndex) async {
    final requestId = ++_chartSelectionRequestId;
    final metric = _selectedMetric;
    final cursorAnnotationManager = _cursorAnnotationManager;
    final cursorMarkerImage = _cursorMarkerImage;
    if (metric == null ||
        cursorAnnotationManager == null ||
        cursorMarkerImage == null) {
      return;
    }

    if (chartPointIndex == null ||
        chartPointIndex < 0 ||
        chartPointIndex >= metric.chartCoordinateIndices.length) {
      final cursorAnnotation = _cursorAnnotation;
      if (cursorAnnotation != null) {
        _cursorAnnotation = null;
        await cursorAnnotationManager.delete(cursorAnnotation);
        if (requestId != _chartSelectionRequestId) {
          return;
        }
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedChartPointIndex = null;
      });
      return;
    }

    final coordinateIndex = metric.chartCoordinateIndices[chartPointIndex];
    if (coordinateIndex < 0 || coordinateIndex >= _trackCoordinates.length) {
      return;
    }

    final coordinate = _trackCoordinates[coordinateIndex];
    final point = Point(coordinates: Position(coordinate[0], coordinate[1]));
    final existingCursorAnnotation = _cursorAnnotation;
    if (existingCursorAnnotation == null) {
      final createdAnnotation = await cursorAnnotationManager.create(
        PointAnnotationOptions(
          geometry: point,
          image: cursorMarkerImage,
          iconSize: 1,
        ),
      );
      if (requestId != _chartSelectionRequestId) {
        await cursorAnnotationManager.delete(createdAnnotation);
        return;
      }
      _cursorAnnotation = createdAnnotation;
    } else {
      try {
        existingCursorAnnotation.geometry = point;
        await cursorAnnotationManager.update(existingCursorAnnotation);
        if (requestId != _chartSelectionRequestId) {
          return;
        }
      } catch (_) {
        final recreatedAnnotation = await cursorAnnotationManager.create(
          PointAnnotationOptions(
            geometry: point,
            image: cursorMarkerImage,
            iconSize: 1,
          ),
        );
        if (requestId != _chartSelectionRequestId) {
          await cursorAnnotationManager.delete(recreatedAnnotation);
          return;
        }
        _cursorAnnotation = recreatedAnnotation;
      }
    }

    await _followCursorIfNeeded(point);
    if (requestId != _chartSelectionRequestId) {
      return;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _selectedChartPointIndex = chartPointIndex;
    });
  }

  Future<Uint8List> _buildCursorMarkerImage(Color primaryColor) async {
    const size = 56.0;
    const outerRadius = 14.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = const ui.Offset(size / 2, size / 2);

    canvas.drawCircle(
      center,
      outerRadius,
      Paint()..color = const Color(0xFFFFFFFF),
    );

    final image = await recorder.endRecording().toImage(
      size.toInt(),
      size.toInt(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  Future<void> _followCursorIfNeeded(Point point) async {
    final map = _map;
    if (map == null || !mounted) {
      return;
    }

    final screenSize = MediaQuery.sizeOf(context);
    final pixel = await map.pixelForCoordinate(point);
    final leftInset = 24.0;
    final rightInset = 180.0;
    final topInset = _topOverlayOffset + 36;
    final bottomInset = 240.0;
    final isVisible =
        pixel.x >= leftInset &&
        pixel.x <= (screenSize.width - rightInset) &&
        pixel.y >= topInset &&
        pixel.y <= (screenSize.height - bottomInset);

    if (!mounted || isVisible) {
      return;
    }

    final cameraState = await map.getCameraState();
    if (!mounted) return;
    await map.easeTo(
      CameraOptions(
        center: point,
        zoom: cameraState.zoom,
        bearing: cameraState.bearing,
        pitch: cameraState.pitch,
        padding: cameraState.padding,
      ),
      MapAnimationOptions(
        duration: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
      ),
    );
  }
}
