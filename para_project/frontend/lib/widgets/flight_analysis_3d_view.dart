import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../core/flight_analysis_replay.dart';
import '../core/map_view_type.dart';

class FlightAnalysis3DView extends StatefulWidget {
  const FlightAnalysis3DView({
    super.key,
    required this.replayData,
    required this.currentIndex,
    required this.cameraMode,
    required this.mapViewType,
    required this.autoDirectorEnabled,
    this.siteLatitude,
    this.siteLongitude,
    this.rangeStartIndex,
    this.rangeEndIndex,
    this.playbackProgress,
    this.isPlaying = false,
    this.height = 380,
  });

  final FlightReplayData replayData;
  final int currentIndex;
  final FlightReplayCameraMode cameraMode;
  final ParaglidingMapViewType mapViewType;
  final bool autoDirectorEnabled;
  final double? siteLatitude;
  final double? siteLongitude;
  final int? rangeStartIndex;
  final int? rangeEndIndex;
  final double? playbackProgress;
  final bool isPlaying;
  final double height;

  @override
  State<FlightAnalysis3DView> createState() => FlightAnalysis3DViewState();
}

class FlightAnalysis3DViewState extends State<FlightAnalysis3DView> {
  static const double _followPitch = 55;
  static const double _cinematicPitch = 59;
  static const double _sidePitch = 62;
  static const double _terrainExaggeration = 1.18;
  static const String _demSourceId = 'analysis-dem';
  static const String _routeSourceId = 'analysis-route';
  static const String _routeShadowLayerId = 'analysis-route-shadow';
  static const String _routeLayerId = 'analysis-route-line';
  static const String _routeProgressGlowLayerId =
      'analysis-route-progress-glow';
  static const String _routeProgressLayerId = 'analysis-route-progress';
  static const String _elevatedRouteSourceId = 'analysis-route-elevated';
  static const String _elevatedRouteLayerId = 'analysis-route-elevated-line';
  static const String _elevatedRouteGlowLayerId =
      'analysis-route-elevated-glow';
  static const String _elevatedRouteProgressLayerId =
      'analysis-route-elevated-progress';
  static const String _elevatedRouteProgressGlowLayerId =
      'analysis-route-elevated-progress-glow';
  static const String _hillshadeLayerId = 'analysis-hillshade';

  MapboxMap? _mapboxMap;
  bool _styleReady = false;
  bool _reportedError = false;
  bool _routeReady = false;
  bool _updatingProgress = false;
  bool _progressPending = false;
  bool _projecting = false;
  bool _projectPending = false;

  FlightReplayFrame get _sample => widget.playbackProgress == null
      ? widget.replayData.frames[_safeCurrentIndex]
      : widget.replayData.sampleFrameForProgress(widget.playbackProgress!);
  double get _distanceProgress => widget.replayData.distanceProgress(_sample);

  Future<void> _updateProgress() async {
    final style = _mapboxMap?.style;
    if (!mounted || !_styleReady || !_routeReady || style == null) return;
    if (_updatingProgress) {
      _progressPending = true;
      return;
    }
    _updatingProgress = true;
    try {
      do {
        _progressPending = false;
        final trim = [_distanceProgress, 1.0];
        final active = <Object>[
          '<=',
          ['get', 'segmentIndex'],
          _safeCurrentIndex.toDouble()
        ];
        await Future.wait([
          for (final id in [_routeProgressGlowLayerId, _routeProgressLayerId])
            style.setStyleLayerProperty(id, 'line-trim-offset', trim),
          if (_terrainAlignment.hasUsableSamples)
            for (final id in [
              _elevatedRouteProgressGlowLayerId,
              _elevatedRouteProgressLayerId
            ])
              style.setStyleLayerProperty(id, 'filter', active),
        ]);
      } while (_progressPending && mounted && _routeReady);
    } finally {
      _updatingProgress = false;
    }
  }

  int _projectionRequestId = 0;
  List<Offset?> _groundPoints = const [];
  Offset? _markerPoint;
  double? _lastMotionBearing;
  final Map<int, double> _terrainElevationCache = <int, double>{};
  FlightReplayTerrainAlignment _terrainAlignment =
      FlightReplayTerrainAlignment.empty;
  bool _terrainSamplingInProgress = false;
  bool _terrainSamplingQueued = false;
  DateTime? _lastTerrainSampleAt;

  Future<Uint8List?> captureSnapshot() async {
    final mapboxMap = _mapboxMap;
    if (mapboxMap == null || !_styleReady) {
      return null;
    }

    try {
      return await mapboxMap.snapshot();
    } catch (_) {
      return null;
    }
  }

  @override
  void didUpdateWidget(covariant FlightAnalysis3DView oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.mapViewType != widget.mapViewType) {
      // A new keyed MapWidget owns the next style. Invalidate the old one.
      _mapboxMap = null;
      _projectionRequestId++;
      _routeReady = false;
      _reportedError = false;
      _groundPoints = const [];
      _markerPoint = null;
      _lastMotionBearing = null;
      _styleReady = false;
      _terrainElevationCache.clear();
      _terrainAlignment = FlightReplayTerrainAlignment.empty;
      _lastTerrainSampleAt = null;
      return;
    }

    if (_mapboxMap == null) return;

    final replayDataChanged =
        oldWidget.replayData.frames != widget.replayData.frames;
    if (replayDataChanged && _styleReady) {
      _projectionRequestId++;
      _groundPoints = const [];
      _markerPoint = null;
      _routeReady = false;
      _lastMotionBearing = null;
      _terrainElevationCache.clear();
      _terrainAlignment = FlightReplayTerrainAlignment.empty;
      _lastTerrainSampleAt = null;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !_styleReady) return;
        await _updateRouteSource();
        await _syncCamera(force: true);
      });
      return;
    }

    final cameraModeChanged = oldWidget.cameraMode != widget.cameraMode;
    final autoDirectorChanged =
        oldWidget.autoDirectorEnabled != widget.autoDirectorEnabled;
    final rangeChanged = oldWidget.rangeStartIndex != widget.rangeStartIndex ||
        oldWidget.rangeEndIndex != widget.rangeEndIndex;
    final playbackProgressChanged =
        oldWidget.playbackProgress != widget.playbackProgress;
    if (cameraModeChanged || autoDirectorChanged) {
      _lastMotionBearing = null;
    }
    final currentIndexChanged = oldWidget.currentIndex != widget.currentIndex;
    if ((currentIndexChanged || rangeChanged || playbackProgressChanged) &&
        _styleReady) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _updateProgress();
        if (!widget.autoDirectorEnabled) _refreshProjection();
      });
    }

    if (cameraModeChanged ||
        autoDirectorChanged ||
        rangeChanged ||
        oldWidget.isPlaying != widget.isPlaying ||
        ((currentIndexChanged || playbackProgressChanged) &&
            (widget.autoDirectorEnabled ||
                widget.cameraMode == FlightReplayCameraMode.follow ||
                widget.cameraMode == FlightReplayCameraMode.perspective ||
                widget.cameraMode == FlightReplayCameraMode.sideView))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncCamera(
            force: cameraModeChanged || autoDirectorChanged || rangeChanged);
      });
    }
  }

  @override
  void dispose() {
    _projectionRequestId += 1;
    _mapboxMap = null;
    _styleReady = false;
    _routeReady = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final replayData = widget.replayData;
    final initialFrame =
        replayData.frames.isEmpty ? null : replayData.frames[_safeCurrentIndex];
    final initialCenter = initialFrame == null
        ? (_sitePoint ?? Point(coordinates: Position(127.7669, 35.9078)))
        : _pointFromFrame(initialFrame);

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            MapWidget(
              key: ValueKey(
                'analysis-3d-${widget.mapViewType.name}',
              ),
              styleUri: _styleUri(widget.mapViewType),
              cameraOptions: CameraOptions(
                center: initialCenter,
                zoom: 13.5,
                pitch: widget.cameraMode == FlightReplayCameraMode.topDown
                    ? 0
                    : widget.cameraMode == FlightReplayCameraMode.sideView
                        ? 72
                        : 56,
                bearing: widget.cameraMode == FlightReplayCameraMode.follow
                    ? (initialFrame?.heading ?? 0)
                    : 0,
              ),
              onMapCreated: _onMapCreated,
              onStyleLoadedListener: _onStyleLoaded,
              onCameraChangeListener: (_) => _refreshProjection(),
              onMapIdleListener: (_) => _refreshProjection(),
              onMapLoadErrorListener: (e) {
                if (!_reportedError) {
                  _reportedError = true;
                  final status =
                      RegExp(r'\b[45]\d\d\b').firstMatch(e.message)?.group(0);
                  debugPrint('Replay map error: ${e.type} ${status ?? ""}');
                }
              },
            ),
            IgnorePointer(
              child: CustomPaint(
                painter: _FlightPositionPainter(_markerPoint),
              ),
            ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.06),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.18),
                    ],
                    stops: const [0.0, 0.35, 1.0],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              bottom: 12,
              child: _TerrainAwareReplayLegend(
                minAltitudeMeters: replayData.minAltitudeMeters,
                maxAltitudeMeters: replayData.maxAltitudeMeters,
                terrainAlignment: _terrainAlignment,
                currentIndex: _safeCurrentIndex,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onMapCreated(MapboxMap mapboxMap) async {
    if (!mounted) return;
    _mapboxMap = mapboxMap;
    if (widget.mapViewType != ParaglidingMapViewType.standard) {
      // Terrain and shading share a single elevation source.
      await mapboxMap.loadStyleJson(jsonEncode({
        'version': 8,
        'sources': {
          _demSourceId: {
            'type': 'raster-dem',
            'url': 'mapbox://mapbox.mapbox-terrain-dem-v1',
            'tileSize': 512,
            'maxzoom': 13,
            'encoding': 'mapbox'
          },
          _routeSourceId: {
            'type': 'geojson',
            'data': jsonDecode(_routeGeoJson()),
            'lineMetrics': true,
            'tolerance': 0.18
          },
        },
        'terrain': {
          'source': _demSourceId,
          'exaggeration': _terrainExaggeration
        },
        'layers': [
          {
            'id': 'terrain-background',
            'type': 'background',
            'paint': {'background-color': '#4C8384'}
          },
          {
            'id': _hillshadeLayerId,
            'type': 'hillshade',
            'source': _demSourceId,
            'paint': {
              'hillshade-illumination-anchor': 'map',
              'hillshade-illumination-direction': 305,
              'hillshade-highlight-color': '#D1ECDA',
              'hillshade-shadow-color': '#081B30',
              'hillshade-accent-color': '#25605C',
              'hillshade-exaggeration': 0.91
            }
          },
          {
            'id': 'outline',
            'type': 'line',
            'source': _routeSourceId,
            'layout': {'line-cap': 'round', 'line-join': 'round'},
            'paint': {
              'line-opacity': 0.82,
              'line-color': '#062639',
              'line-width': 7.0
            }
          },
          {
            'id': 'baseline',
            'type': 'line',
            'source': _routeSourceId,
            'layout': {'line-cap': 'round', 'line-join': 'round'},
            'paint': {
              'line-opacity': 0.93,
              'line-color': '#70F6E0',
              'line-width': 3.5
            }
          },
        ],
      }));
      if (!mounted || _mapboxMap != mapboxMap) return;
      _styleReady = true;
      await _updateRouteSource();
    }
    if (!mounted || _mapboxMap != mapboxMap) return;
    final inset = widget.height > 520 ? 220.0 : 10.0;
    await mapboxMap.logo
        .updateSettings(LogoSettings(marginBottom: inset, marginLeft: 12));
    await mapboxMap.attribution.updateSettings(AttributionSettings(
        position: OrnamentPosition.BOTTOM_RIGHT,
        marginBottom: inset,
        marginRight: 12));
    await mapboxMap.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
    await mapboxMap.compass.updateSettings(CompassSettings(enabled: false));
    await _syncCamera(force: true);
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    if (!mounted ||
        _styleReady ||
        widget.mapViewType != ParaglidingMapViewType.standard) {
      return;
    }
    _styleReady = true;
    await _configureStyle();
    await _syncCamera(force: true);
  }

  Future<void> _configureStyle() async {
    final mapboxMap = _mapboxMap;
    if (mapboxMap == null) {
      return;
    }

    await _ensureDemSource();
    await _ensureTerrain();
    await _ensureHillshadeLayer();
    await _updateRouteSource();
  }

  Future<void> _ensureDemSource() async {
    final style = _mapboxMap?.style;
    if (style == null) {
      return;
    }

    try {
      final source = await style.getSource(_demSourceId);
      if (source != null) {
        return;
      }
    } catch (_) {
      // no-op
    }

    await style.addSource(
      RasterDemSource(
        id: _demSourceId,
        url: 'mapbox://mapbox.mapbox-terrain-dem-v1',
        tileSize: 512,
        maxzoom: 13,
        prefetchZoomDelta: 0,
        encoding: Encoding.MAPBOX,
      ),
    );
  }

  Future<void> _ensureTerrain() async {
    final style = _mapboxMap?.style;
    if (style == null) {
      return;
    }
    await style.setStyleTerrain(
      jsonEncode({
        'source': _demSourceId,
        'exaggeration': _terrainExaggeration,
      }),
    );
  }

  Future<void> _ensureHillshadeLayer() async {
    final style = _mapboxMap?.style;
    if (style == null) {
      return;
    }

    try {
      final existing = await style.getLayer(_hillshadeLayerId);
      if (existing != null) {
        return;
      }
    } catch (_) {
      // no-op
    }

    await style.addLayer(
      HillshadeLayer(
        id: _hillshadeLayerId,
        sourceId: _demSourceId,
        slot: LayerSlot.BOTTOM,
        hillshadeExaggeration: 0.66,
        hillshadeHighlightColor: const Color(0xFFECFFF4).toARGB32(),
        hillshadeShadowColor: const Color(0xFF061626).toARGB32(),
        hillshadeAccentColor: const Color(0xFF39695F).toARGB32(),
        hillshadeIlluminationAnchor: HillshadeIlluminationAnchor.MAP,
      ),
    );
  }

  Future<void> _updateRouteSource() async {
    final style = _mapboxMap?.style;
    if (style == null || widget.replayData.frames.length < 2) {
      return;
    }

    _routeReady = false;
    await _updateGeoJsonSource(
      id: _routeSourceId,
      data: _routeGeoJson(),
      lineMetrics: true,
      tolerance: 0.18,
    );

    if (_terrainAlignment.hasUsableSamples) {
      await _updateGeoJsonSource(
        id: _elevatedRouteSourceId,
        data: _elevatedRouteGeoJson(),
        lineMetrics: false,
        tolerance: 0.08,
      );
    } else {
      await _removeLayerIfExists(_elevatedRouteProgressGlowLayerId);
      await _removeLayerIfExists(_elevatedRouteProgressLayerId);
      await _removeLayerIfExists(_elevatedRouteGlowLayerId);
      await _removeLayerIfExists(_elevatedRouteLayerId);
      await _removeSourceIfExists(_elevatedRouteSourceId);
    }

    await _syncRouteLayers();
    _routeReady = true;
    await _updateProgress();
  }

  Future<void> _updateGeoJsonSource({
    required String id,
    required String data,
    required bool lineMetrics,
    required double tolerance,
  }) async {
    final style = _mapboxMap?.style;
    if (style == null) {
      return;
    }

    GeoJsonSource? existingSource;
    try {
      final source = await style.getSource(id);
      if (source is GeoJsonSource) {
        existingSource = source;
      }
    } catch (_) {
      existingSource = null;
    }

    if (existingSource == null) {
      await style.addSource(
        GeoJsonSource(
          id: id,
          data: data,
          lineMetrics: lineMetrics,
          tolerance: tolerance,
        ),
      );
      return;
    }

    await existingSource.updateGeoJSON(data);
  }

  Future<void> _syncRouteLayers() async {
    final replayData = widget.replayData;
    if (replayData.frames.length < 2) {
      return;
    }

    final progress = _distanceProgress;
    final activeFilter = <Object>[
      '<=',
      ['get', 'segmentIndex'],
      _safeCurrentIndex.toDouble(),
    ];
    await _ensureRouteLayer(
      LineLayer(
        id: _routeShadowLayerId,
        sourceId: _routeSourceId,
        lineJoin: LineJoin.ROUND,
        lineCap: LineCap.ROUND,
        lineColor: const Color(0x3A142433).toARGB32(),
        lineWidth: 10.0,
        lineOpacity: 0.72,
        lineBlur: 1.8,
      ),
    );
    await _ensureRouteLayer(
      LineLayer(
        id: _routeLayerId,
        sourceId: _routeSourceId,
        lineJoin: LineJoin.ROUND,
        lineCap: LineCap.ROUND,
        lineWidth: 3.6,
        lineOpacity: 0.88,
        lineColor: const Color(0xFF71E2E0).toARGB32(),
      ),
    );
    await _ensureRouteLayer(
      LineLayer(
        id: _routeProgressGlowLayerId,
        sourceId: _routeSourceId,
        lineJoin: LineJoin.ROUND,
        lineCap: LineCap.ROUND,
        lineColor: const Color(0x80A7F3FF).toARGB32(),
        lineWidth: 11.0,
        lineOpacity: 0.82,
        lineBlur: 1.4,
        lineTrimOffset: [progress, 1.0],
      ),
    );
    await _ensureRouteLayer(
      LineLayer(
        id: _routeProgressLayerId,
        sourceId: _routeSourceId,
        lineJoin: LineJoin.ROUND,
        lineCap: LineCap.ROUND,
        lineWidth: 4.6,
        lineOpacity: 0.96,
        lineColor: const Color(0xFFFFC072).toARGB32(),
        lineTrimOffset: [progress, 1.0],
      ),
    );

    if (_terrainAlignment.hasUsableSamples) {
      final zOffsetExpression = <Object>['get', 'zOffset'];
      await _ensureRouteLayer(
        LineLayer(
          id: _elevatedRouteGlowLayerId,
          sourceId: _elevatedRouteSourceId,
          lineJoin: LineJoin.ROUND,
          lineCap: LineCap.ROUND,
          lineWidth: 7.6,
          lineOpacity: 0.38,
          lineBlur: 1.2,
          lineColor: const Color(0x70253E58).toARGB32(),
          lineOcclusionOpacity: 0.16,
          lineZOffsetExpression: zOffsetExpression,
        ),
      );
      await _ensureRouteLayer(
        LineLayer(
          id: _elevatedRouteLayerId,
          sourceId: _elevatedRouteSourceId,
          lineJoin: LineJoin.ROUND,
          lineCap: LineCap.ROUND,
          lineWidth: 3.8,
          lineOpacity: 0.92,
          lineColorExpression: _elevatedRouteColorExpression(),
          lineOcclusionOpacity: 0.22,
          lineZOffsetExpression: zOffsetExpression,
        ),
      );
      await _ensureRouteLayer(
        LineLayer(
          id: _elevatedRouteProgressGlowLayerId,
          sourceId: _elevatedRouteSourceId,
          filter: activeFilter,
          lineJoin: LineJoin.ROUND,
          lineCap: LineCap.ROUND,
          lineWidth: 10.8,
          lineOpacity: 0.72,
          lineBlur: 1.4,
          lineColor: const Color(0x66E0F6FF).toARGB32(),
          lineOcclusionOpacity: 0.22,
          lineZOffsetExpression: zOffsetExpression,
        ),
      );
      await _ensureRouteLayer(
        LineLayer(
          id: _elevatedRouteProgressLayerId,
          sourceId: _elevatedRouteSourceId,
          filter: activeFilter,
          lineJoin: LineJoin.ROUND,
          lineCap: LineCap.ROUND,
          lineWidth: 5.0,
          lineOpacity: 1.0,
          lineColorExpression: _elevatedProgressColorExpression(),
          lineOcclusionOpacity: 0.28,
          lineZOffsetExpression: zOffsetExpression,
        ),
      );
    }
  }

  Future<void> _ensureRouteLayer(LineLayer layer) async {
    final style = _mapboxMap?.style;
    if (style == null) {
      return;
    }

    try {
      final existing = await style.getLayer(layer.id);
      if (existing == null) {
        await style.addLayer(layer);
        return;
      }
      await style.updateLayer(layer);
      return;
    } catch (_) {
      // no-op
    }

    await style.addLayer(layer);
  }

  Future<void> _syncCamera({bool force = false}) async {
    final mapboxMap = _mapboxMap;
    final replayData = widget.replayData;
    if (!mounted ||
        mapboxMap == null ||
        !_styleReady ||
        !replayData.hasFrames) {
      return;
    }

    if (widget.autoDirectorEnabled) {
      await _syncAutoDirectedCamera(force: force);
      return;
    }

    final currentFrame = _sample;
    final animation = MapAnimationOptions(
      duration: widget.isPlaying ? 80 : (force ? 780 : 520),
    );

    switch (widget.cameraMode) {
      case FlightReplayCameraMode.follow:
        final leadIndex = replayData.futureFrameIndex(
          _safeCurrentIndex,
          minimumLeadFrames: 5,
          maximumLeadFrames: 16,
        );
        final leadFrame = replayData.frames[leadIndex];
        final focusPoint = _blendedFocusPoint(
          currentFrame,
          leadFrame,
          weight: 0.58,
        );
        await mapboxMap.easeTo(
          CameraOptions(
            center: focusPoint,
            zoom: _zoomForFrame(currentFrame, cinematic: false),
            bearing: _motionBearing(
              replayData,
              leadIndex: leadIndex,
              currentFrame: currentFrame,
              smoothing: force ? 0.72 : 0.42,
            ),
            pitch: _followPitch,
            padding: MbxEdgeInsets(top: 72, left: 24, bottom: 214, right: 24),
          ),
          animation,
        );
      case FlightReplayCameraMode.overview:
        await _fitToRoute(
          pitch: 50,
          bearing: 0,
          maxZoom: 15.7,
          duration: force ? 860 : 560,
        );
      case FlightReplayCameraMode.topDown:
        await _fitToRoute(
          pitch: 0,
          bearing: 0,
          maxZoom: 15.5,
          duration: force ? 820 : 520,
        );
      case FlightReplayCameraMode.perspective:
        final leadIndex = replayData.futureFrameIndex(
          _safeCurrentIndex,
          minimumLeadFrames: 8,
          maximumLeadFrames: 22,
        );
        final leadFrame = replayData.frames[leadIndex];
        await mapboxMap.easeTo(
          CameraOptions(
            center: _blendedFocusPoint(
              currentFrame,
              leadFrame,
              weight: 0.80,
            ),
            zoom: _zoomForFrame(currentFrame, cinematic: true),
            bearing: _motionBearing(
              replayData,
              leadIndex: leadIndex,
              currentFrame: currentFrame,
              smoothing: force ? 0.78 : 0.48,
            ),
            pitch: _cinematicPitch,
            padding: MbxEdgeInsets(top: 56, left: 18, bottom: 232, right: 18),
          ),
          MapAnimationOptions(
              duration: widget.isPlaying ? 80 : (force ? 940 : 620)),
        );
      case FlightReplayCameraMode.sideView:
        final leadIndex = replayData.futureFrameIndex(
          _safeCurrentIndex,
          minimumLeadFrames: 7,
          maximumLeadFrames: 24,
        );
        final leadFrame = replayData.frames[leadIndex];
        final travelBearing = _motionBearing(
          replayData,
          leadIndex: leadIndex,
          currentFrame: currentFrame,
          smoothing: force ? 0.84 : 0.50,
        );
        await mapboxMap.easeTo(
          CameraOptions(
            center: _blendedFocusPoint(
              currentFrame,
              leadFrame,
              weight: 0.74,
            ),
            zoom: _zoomForFrame(currentFrame, cinematic: true) - 0.35,
            bearing: _blendBearing(travelBearing, travelBearing + 34, 0.34),
            pitch: _sidePitch,
            padding: MbxEdgeInsets(top: 54, left: 16, bottom: 224, right: 16),
          ),
          MapAnimationOptions(
              duration: widget.isPlaying ? 80 : (force ? 980 : 660)),
        );
    }

    await _refreshProjection();
  }

  // Use a stable course while circling. Progress follows time, even across
  // sparse fixes. Starting a long easing animation at each fix can stall the camera.
  Future<void> _syncAutoDirectedCamera({bool force = false}) async {
    final map = _mapboxMap;
    if (!mounted ||
        map == null ||
        !_styleReady ||
        !widget.replayData.hasFrames) {
      return;
    }
    final pose = widget.replayData.trackingCamera(
      _sample,
      startIndex: _safeRangeStartIndex,
      endIndex: _safeRangeEndIndex,
    );
    final options = CameraOptions(
      center: Point(coordinates: Position(pose.longitude, pose.latitude)),
      pitch: pose.pitch,
      bearing: pose.bearing,
      zoom: pose.zoom,
      padding: MbxEdgeInsets(top: 58, left: 14, bottom: 126, right: 14),
    );
    if (widget.isPlaying) {
      await map.setCamera(options);
    } else {
      await map.easeTo(
          options, MapAnimationOptions(duration: force ? 550 : 320));
    }
    await _refreshProjection();
  }

  Future<void> _fitToRoute({
    required double pitch,
    required double bearing,
    required double maxZoom,
    required int duration,
    int? startIndex,
    int? endIndex,
    MbxEdgeInsets? padding,
  }) async {
    final mapboxMap = _mapboxMap;
    final replayData = widget.replayData;
    if (mapboxMap == null || !replayData.hasFrames) {
      return;
    }

    final safeStart = (startIndex ?? 0).clamp(0, replayData.frames.length - 1);
    final safeEnd = (endIndex ?? replayData.frames.length - 1)
        .clamp(safeStart, replayData.frames.length - 1);
    final targetFrames = replayData.frames.sublist(safeStart, safeEnd + 1);

    final points = targetFrames
        .map((frame) => _pointFromFrame(frame))
        .toList(growable: false);
    final camera = await mapboxMap.cameraForCoordinatesPadding(
      points,
      CameraOptions(
        pitch: pitch,
        bearing: bearing,
      ),
      padding ?? MbxEdgeInsets(top: 54, left: 40, bottom: 68, right: 40),
      maxZoom,
      null,
    );
    await mapboxMap.easeTo(
      CameraOptions(
        center: camera.center,
        zoom: camera.zoom,
        bearing: camera.bearing,
        pitch: camera.pitch,
      ),
      MapAnimationOptions(duration: duration),
    );
  }

  List<Object> _elevatedRouteColorExpression() {
    return const [
      'interpolate',
      ['linear'],
      [
        'coalesce',
        ['get', 'normalizedAltitude'],
        0.0
      ],
      0.0,
      ['rgba', 91, 192, 235, 0.82],
      0.42,
      ['rgba', 67, 97, 238, 0.88],
      0.78,
      ['rgba', 244, 162, 97, 0.92],
      1.0,
      ['rgba', 231, 111, 81, 0.94],
    ];
  }

  List<Object> _elevatedProgressColorExpression() {
    return const [
      'interpolate',
      ['linear'],
      [
        'coalesce',
        ['get', 'normalizedAltitude'],
        0.0
      ],
      0.0,
      ['rgba', 255, 255, 255, 0.94],
      0.42,
      ['rgba', 167, 243, 255, 0.98],
      0.82,
      ['rgba', 94, 203, 255, 1.0],
      1.0,
      ['rgba', 67, 97, 238, 1.0],
    ];
  }

  Point _blendedFocusPoint(
    FlightReplayFrame currentFrame,
    FlightReplayFrame leadFrame, {
    required double weight,
  }) {
    return Point(
      coordinates: Position(
        ui.lerpDouble(currentFrame.longitude, leadFrame.longitude, weight) ??
            currentFrame.longitude,
        ui.lerpDouble(currentFrame.latitude, leadFrame.latitude, weight) ??
            currentFrame.latitude,
      ),
    );
  }

  double _zoomForFrame(
    FlightReplayFrame frame, {
    required bool cinematic,
  }) {
    final speedRatio = (frame.speedMps / 15.0).clamp(0.0, 1.0);
    final start = cinematic ? 14.0 : 14.2;
    final end = cinematic ? 13.5 : 13.7;
    return ui.lerpDouble(start, end, speedRatio) ?? start;
  }

  double _motionBearing(
    FlightReplayData replayData, {
    required int leadIndex,
    required FlightReplayFrame currentFrame,
    required double smoothing,
  }) {
    final targetBearing = replayData.bearingBetweenIndices(
      _safeCurrentIndex,
      leadIndex,
    );
    final blendedTarget = _blendBearing(
      currentFrame.heading,
      targetBearing,
      0.72,
    );
    final previous = _lastMotionBearing ?? blendedTarget;
    final next = _blendBearing(previous, blendedTarget, smoothing);
    _lastMotionBearing = next;
    return next;
  }

  double _blendBearing(double from, double to, double t) {
    final delta = ((to - from + 540) % 360) - 180;
    return ((from + (delta * t)) % 360 + 360) % 360;
  }

  int get _safeRangeStartIndex {
    if (!widget.replayData.hasFrames) {
      return 0;
    }
    return (widget.rangeStartIndex ?? 0)
        .clamp(0, widget.replayData.frames.length - 1)
        .toInt();
  }

  int get _safeRangeEndIndex {
    if (!widget.replayData.hasFrames) {
      return 0;
    }
    return (widget.rangeEndIndex ?? widget.replayData.frames.length - 1)
        .clamp(_safeRangeStartIndex, widget.replayData.frames.length - 1)
        .toInt();
  }

  Future<void> _refreshProjection() async {
    if (!mounted || !_styleReady) return;
    if (_projecting) {
      _projectPending = true;
      return;
    }
    _projecting = true;
    try {
      do {
        _projectPending = false;
        await _projectCurrent();
      } while (mounted && _projectPending);
    } finally {
      _projecting = false;
    }
  }

  Future<void> _projectCurrent() async {
    final mapboxMap = _mapboxMap;
    final replayData = widget.replayData;
    if (mapboxMap == null || !_styleReady || replayData.frames.isEmpty) {
      return;
    }

    final requestId = ++_projectionRequestId;
    final moving = widget.isPlaying;
    final coordinates = <Point>[
      _pointFromFrame(_sample),
      if (!moving)
        for (final frame in replayData.frames) _pointFromFrame(frame),
    ];
    final pixels = await mapboxMap.pixelsForCoordinates(coordinates);
    if (!mounted || requestId != _projectionRequestId || pixels.isEmpty) return;
    Offset? projected(ScreenCoordinate? p) =>
        p == null ? null : Offset(p.x, p.y);
    // Only a paused map needs screen coordinates for terrain sampling.
    if (moving != widget.isPlaying) return;
    if (!moving && pixels.length == replayData.frames.length + 1) {
      _groundPoints = pixels.skip(1).map(projected).toList(growable: false);
    }
    final marker = projected(pixels.first);
    if (_markerPoint != marker) {
      setState(() => _markerPoint = marker);
    }
    if (moving) return;
    _scheduleTerrainSampling();
  }

  Point? get _sitePoint {
    if (widget.siteLatitude == null || widget.siteLongitude == null) {
      return null;
    }
    return Point(
      coordinates: Position(widget.siteLongitude!, widget.siteLatitude!),
    );
  }

  Point _pointFromFrame(FlightReplayFrame frame) {
    return Point(
      coordinates: Position(frame.longitude, frame.latitude),
    );
  }

  int get _safeCurrentIndex {
    if (!widget.replayData.hasFrames) {
      return 0;
    }
    return math.min(
      math.max(0, widget.currentIndex),
      widget.replayData.frames.length - 1,
    );
  }

  String _styleUri(ParaglidingMapViewType type) {
    return type == ParaglidingMapViewType.standard ? MapboxStyles.OUTDOORS : '';
  }

  String _routeGeoJson() {
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'properties': {
            'id': 'analysis-route',
          },
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              for (final frame in widget.replayData.frames)
                [frame.longitude, frame.latitude],
            ],
          },
        },
      ],
    });
  }

  String _elevatedRouteGeoJson() {
    final replayData = widget.replayData;
    if (!_terrainAlignment.hasUsableSamples || replayData.frames.length < 2) {
      return jsonEncode({
        'type': 'FeatureCollection',
        'features': const <Object>[],
      });
    }

    final features = <Map<String, Object?>>[];
    for (var index = 1; index < replayData.frames.length; index++) {
      final previous = replayData.frames[index - 1];
      final current = replayData.frames[index];
      final startAlignment = _terrainAlignment.frameAt(index - 1);
      final endAlignment = _terrainAlignment.frameAt(index);
      final altitudeAverage =
          (previous.displayAltitudeMeters + current.displayAltitudeMeters) / 2;
      final normalizedAltitude =
          (altitudeAverage - replayData.minAltitudeMeters) /
              math.max(
                1.0,
                replayData.maxAltitudeMeters - replayData.minAltitudeMeters,
              );
      features.add({
        'type': 'Feature',
        'properties': {
          'segmentIndex': index.toDouble(),
          'zOffset': ((startAlignment.visualClearanceMeters +
                      endAlignment.visualClearanceMeters) /
                  2)
              .clamp(1.4, 20000.0),
          'normalizedAltitude': normalizedAltitude.clamp(0.0, 1.0),
          'isThermal': _segmentIsThermal(index) ? 1 : 0,
        },
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [previous.longitude, previous.latitude],
            [current.longitude, current.latitude],
          ],
        },
      });
    }

    return jsonEncode({
      'type': 'FeatureCollection',
      'features': features,
    });
  }

  bool _segmentIsThermal(int index) {
    for (final segment in widget.replayData.thermalSegments) {
      if (index >= segment.startIndex && index <= segment.endIndex) {
        return true;
      }
    }
    return false;
  }

  Future<void> _removeLayerIfExists(String id) async {
    final style = _mapboxMap?.style;
    if (style == null) {
      return;
    }
    try {
      final layer = await style.getLayer(id);
      if (layer != null) {
        await style.removeStyleLayer(id);
      }
    } catch (_) {
      // no-op
    }
  }

  Future<void> _removeSourceIfExists(String id) async {
    final style = _mapboxMap?.style;
    if (style == null) {
      return;
    }
    try {
      final source = await style.getSource(id);
      if (source != null) {
        await style.removeStyleSource(id);
      }
    } catch (_) {
      // no-op
    }
  }

  void _scheduleTerrainSampling() {
    if (!mounted ||
        widget.isPlaying ||
        !_styleReady ||
        widget.replayData.frames.isEmpty) {
      return;
    }
    final now = DateTime.now();
    const minimumGap = Duration(milliseconds: 520);
    if (_lastTerrainSampleAt != null &&
        now.difference(_lastTerrainSampleAt!) < minimumGap) {
      return;
    }
    if (_terrainAlignment.hasUsableSamples &&
        _hasDenseTerrainCoverageAroundCurrent()) {
      return;
    }
    if (_terrainSamplingInProgress) {
      _terrainSamplingQueued = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sampleVisibleTerrainElevations();
    });
  }

  Future<void> _sampleVisibleTerrainElevations() async {
    final mapboxMap = _mapboxMap;
    if (!mounted ||
        widget.isPlaying ||
        !_styleReady ||
        mapboxMap == null ||
        widget.replayData.frames.isEmpty ||
        _terrainSamplingInProgress) {
      return;
    }

    final frames = widget.replayData.frames;
    final candidateIndices = _buildTerrainSamplingCandidates();

    if (candidateIndices.isEmpty) {
      return;
    }

    _terrainSamplingInProgress = true;
    _lastTerrainSampleAt = DateTime.now();
    try {
      var added = false;
      for (var order = 0; order < candidateIndices.length; order++) {
        final index = candidateIndices[order];
        final elevation = await mapboxMap.getElevation(
          _pointFromFrame(frames[index]),
        );
        if (!mounted ||
            _mapboxMap != mapboxMap ||
            widget.replayData.frames != frames ||
            widget.isPlaying) {
          return;
        }
        if (elevation == null || !elevation.isFinite) {
          continue;
        }
        _terrainElevationCache[index] = elevation / _terrainExaggeration;
        added = true;
        if (order % 6 == 5) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      if (!added || !mounted) {
        return;
      }

      final terrainSeries = List<double?>.filled(
        widget.replayData.frames.length,
        null,
      );
      for (final entry in _terrainElevationCache.entries) {
        if (entry.key >= 0 && entry.key < terrainSeries.length) {
          terrainSeries[entry.key] = entry.value;
        }
      }

      final alignment = FlightReplayTerrainAlignment.fromTerrainSamples(
        widget.replayData,
        terrainSeries,
      );
      if (!mounted) {
        return;
      }

      setState(() {
        _terrainAlignment = alignment;
      });
      await _updateRouteSource();
    } finally {
      _terrainSamplingInProgress = false;
      if (_terrainSamplingQueued) {
        _terrainSamplingQueued = false;
        _scheduleTerrainSampling();
      }
    }
  }

  bool _hasDenseTerrainCoverageAroundCurrent() {
    final frameCount = widget.replayData.frames.length;
    if (frameCount < 2) {
      return true;
    }
    const radius = 22;
    final start = math.max(0, _safeCurrentIndex - radius);
    final end = math.min(frameCount - 1, _safeCurrentIndex + radius);
    var covered = 0;
    var total = 0;
    for (var index = start; index <= end; index += 2) {
      total += 1;
      if (_terrainElevationCache.containsKey(index)) {
        covered += 1;
      }
    }
    if (total == 0) {
      return true;
    }
    return covered / total >= 0.82;
  }

  List<int> _buildTerrainSamplingCandidates() {
    final frameCount = widget.replayData.frames.length;
    if (frameCount < 2) {
      return const [];
    }

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final viewportHeight = widget.height;
    const limit = 42;
    final result = <int>[];

    bool isVisible(int index) {
      if (index < 0 || index >= _groundPoints.length) {
        return false;
      }
      final point = _groundPoints[index];
      if (point == null) {
        return false;
      }
      return point.dx >= -32 &&
          point.dx <= viewportWidth + 32 &&
          point.dy >= -32 &&
          point.dy <= viewportHeight + 32;
    }

    void addIndex(int index) {
      if (result.length >= limit) {
        return;
      }
      if (index < 0 || index >= frameCount) {
        return;
      }
      if (_terrainElevationCache.containsKey(index) || !isVisible(index)) {
        return;
      }
      if (!result.contains(index)) {
        result.add(index);
      }
    }

    const localRadius = 28;
    addIndex(_safeCurrentIndex);
    for (var offset = 1; offset <= localRadius; offset++) {
      addIndex(_safeCurrentIndex + offset);
      addIndex(_safeCurrentIndex - offset);
      if (result.length >= limit) {
        return result;
      }
    }

    addIndex(0);
    addIndex(frameCount - 1);
    addIndex(widget.replayData.highestFrameIndex);
    addIndex(widget.replayData.takeoffFrameIndex);
    addIndex(widget.replayData.landingFrameIndex);
    for (final segment in widget.replayData.thermalSegments) {
      addIndex(segment.startIndex);
      addIndex(segment.endIndex);
      if (result.length >= limit) {
        return result;
      }
    }

    final visibleStep = frameCount > 1200
        ? 16
        : frameCount > 700
            ? 12
            : frameCount > 360
                ? 8
                : 5;
    for (var index = 0; index < frameCount; index += visibleStep) {
      addIndex(index);
      if (result.length >= limit) {
        break;
      }
    }

    return result;
  }
}

class _FlightPositionPainter extends CustomPainter {
  const _FlightPositionPainter(this.point);

  final Offset? point;

  @override
  void paint(ui.Canvas canvas, ui.Size size) {
    final center = point;
    if (center == null ||
        !center.isFinite ||
        !(Offset.zero & size).contains(center)) {
      return;
    }

    // Anchor the marker to the map projection even when both endpoints
    // are outside the viewport. Terrain and altitude belong to the map.
    final paint = Paint()..color = const Color(0x50051C2B);
    canvas.drawCircle(center, 16, paint);
    canvas.drawCircle(center, 11, paint..color = const Color(0xFF082535));
    canvas.drawCircle(center, 9, paint..color = Colors.white);
    canvas.drawCircle(center, 6, paint..color = const Color(0xFFFF5733));
  }

  @override
  bool shouldRepaint(covariant _FlightPositionPainter oldDelegate) =>
      point != oldDelegate.point;
}

class _TerrainAwareReplayLegend extends StatelessWidget {
  const _TerrainAwareReplayLegend({
    required this.minAltitudeMeters,
    required this.maxAltitudeMeters,
    required this.terrainAlignment,
    required this.currentIndex,
  });

  final double minAltitudeMeters;
  final double maxAltitudeMeters;
  final FlightReplayTerrainAlignment terrainAlignment;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final altitudeSpan = (maxAltitudeMeters - minAltitudeMeters).abs();
    final clearanceText = terrainAlignment.hasUsableSamples
        ? '지면 대비 ${terrainAlignment.visualClearanceAt(currentIndex).toStringAsFixed(0)}m'
        : '지형 정렬 보정 중';
    final biasText = terrainAlignment.biasApplied
        ? '보정 ${terrainAlignment.altitudeBiasMeters.toStringAsFixed(0)}m'
        : '보정 최소화';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF11202C).withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '경로 해석',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 10,
                    decoration: const BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.circular(999)),
                      gradient: LinearGradient(
                        colors: [
                          Color(0xFF5BC0EB),
                          Color(0xFF4361EE),
                          Color(0xFFF4A261),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const _LegendChip(
                  color: Color(0xCCFFD166),
                  label: '써멀 추정',
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '낮은 고도',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(width: 12),
                Text(
                  '높은 고도',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _LegendChip(
                  color: Color(0xFFA8E063),
                  label: '이륙 추정',
                ),
                _LegendChip(
                  color: Color(0xFFFFB74D),
                  label: '착륙 추정',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '고도 폭 ${altitudeSpan.toStringAsFixed(0)}m',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.76),
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              clearanceText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 2),
            Text(
              biasText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.60),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}
