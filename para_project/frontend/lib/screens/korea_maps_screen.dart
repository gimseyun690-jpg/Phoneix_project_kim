import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app.dart';
import '../core/favorite_sites_store.dart';
import '../core/kmz_site_catalog.dart';
import '../core/korea_flight_guide.dart';
import '../core/korea_weather_map_service.dart';
import '../core/live_weather_service.dart';
import '../core/map_view_type.dart';
import '../core/utils.dart';
import '../models/app_models.dart';
import '../repositories/app_repository.dart';
import '../widgets/launch_site_layer.dart';
import '../widgets/wind_briefing.dart';
import 'site_list_screen.dart';

class KoreaMapsScreen extends StatefulWidget {
  const KoreaMapsScreen({
    super.key,
    required this.repository,
    required this.user,
  });

  final AppRepository repository;
  final AppUser user;

  @override
  State<KoreaMapsScreen> createState() => _KoreaMapsScreenState();
}

enum _BaseMap { relief, satellite, standard }

class _KoreaMapsScreenState extends State<KoreaMapsScreen>
    with WidgetsBindingObserver {
  final _mapController = MapController();
  final _service = KoreaWeatherMapService();
  final _favorites = FavoriteSitesStore();
  Set<String> _saved = {};
  static const _mapKey = 'briefing_map_style';
  _BaseMap _base = _BaseMap.relief;
  bool _showZones = false;
  List<KoreaSiteMapSnapshot> _registered = [];
  List<ImportedParaglidingSite> _imported = [];
  bool _loading = true;
  bool _failed = false;
  int _requests = 0;
  LatLng? _point;
  MapSiteSelection? _selection;
  KoreaSiteMapSnapshot? _registeredSite;
  ImportedParaglidingSite? _importedSite;
  LiveWeatherSnapshot? _weather;
  List<LiveWeatherForecastItem> _forecast = [];
  String? _error;
  bool _busy = false;
  String _areaLabel = '선택 지점';

  StreamSubscription<Position>? _positionSubscription;
  LatLng? _currentLocation;
  String? _locationError;
  bool _locating = false;
  bool _followCurrentLocation = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _requests++;
    _positionSubscription?.cancel();
    _mapController.dispose();
    _service.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _point != null && !_busy) {
      unawaited(_query(force: true));
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final style = prefs.getString(_mapKey);
      if (!mounted) return;
      _base = _BaseMap.values.where((e) => e.name == style).firstOrNull ??
          _BaseMap.relief;
      final places =
          await widget.repository.getSites(pilotLevel: widget.user.pilotLevel);
      final sites = await ImportedParaglidingSiteCatalog.load();
      final snapshots =
          await _service.loadSiteSnapshots(places, forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _registered = snapshots;
        _imported = sites;
        _loading = false;
      });
      await _readFavorites();
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _readFavorites() async {
    final entries = await _favorites.loadFavorites();
    if (mounted) {
      setState(() => _saved = entries.map((e) => e.storageKey).toSet());
    }
  }

  FavoriteSiteEntry? get _favorite {
    final key = _selection;
    if (key == null) return null;
    return key.isImported
        ? FavoriteSiteEntry.imported(key.importedSiteSourceId)
        : FavoriteSiteEntry.registered(key.siteId);
  }

  Future<void> _toggle(FavoriteSiteEntry entry) async {
    final values = await _favorites.toggle(entry);
    if (mounted) {
      setState(() => _saved = values.map((v) => v.storageKey).toSet());
    }
  }

  Future<void> _openList() async {
    final chosen = await Navigator.of(context).push<MapSiteSelection>(
        MaterialPageRoute(
            builder: (ctx) => Scaffold(
                appBar: AppBar(title: const Text('활공장 찾기')),
                body: SiteListScreen(
                    repository: widget.repository,
                    user: widget.user,
                    importedSites: _imported,
                    selectedSite: _selection,
                    onSelectSiteForMap: (s) => Navigator.pop(ctx, s)))));
    if (!mounted) return;
    unawaited(_readFavorites());
    if (chosen != null) _selectSite(chosen);
  }

  void _selectSite(MapSiteSelection s) {
    final site =
        _registered.where((r) => s.matchesRegistered(r.site.id)).firstOrNull;
    final other =
        _imported.where((e) => s.matchesImported(e.sourceId)).firstOrNull;
    if (site == null && other == null) return;
    final p = site != null
        ? LatLng(site.metadata.latitude, site.metadata.longitude)
        : LatLng(other!.latitude, other.longitude);
    _choose(p, site: site, other: other, selection: s);
  }

  void _choose(LatLng point,
      {MapSiteSelection? selection,
      KoreaSiteMapSnapshot? site,
      ImportedParaglidingSite? other,
      bool following = false}) {
    setState(() {
      _selection = selection;
      _point = point;
      _registeredSite = site;
      _importedSite = other;
      _weather = site?.weather;
      _forecast = [];
      _error = null;
      _areaLabel = '선택 지점';
      _followCurrentLocation = following;
    });
    _mapController.move(point, math.max(_mapController.camera.zoom, 11.8),
        offset: Offset(26, MediaQuery.sizeOf(context).height < 680 ? 22 : 51));
    unawaited(_query());
  }

  void _selectPoint(LatLng point) => _choose(point);
  void _close() {
    _requests++;
    setState(() {
      _busy = false;
      _point = null;
      _selection = null;
      _registeredSite = null;
      _importedSite = null;
      _weather = null;
      _forecast = [];
      _error = null;
      _followCurrentLocation = false;
    });
  }

  Future<void> _query({bool force = false}) async {
    final point = _point;
    if (point == null) return;
    final request = ++_requests;
    final site = _registeredSite;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final (area, snapshots, forecast) = await (
        site == null
            ? _service.loadAreaWeather(
                latitude: point.latitude,
                longitude: point.longitude,
                siteSnapshots: _registered,
                forceRefresh: force)
            : Future<KoreaAreaWeatherSnapshot?>.value(),
        site == null
            ? Future<List<KoreaSiteMapSnapshot>>.value(const [])
            : _service.loadSiteSnapshots([site.site], forceRefresh: force),
        _service.loadShortTermForecast(
            latitude: point.latitude,
            longitude: point.longitude,
            forceRefresh: force),
      ).wait;
      if (!mounted || request != _requests) return;
      final refreshed = snapshots.firstOrNull;
      setState(() {
        _weather = refreshed?.weather ?? area?.weather;
        _forecast = forecast;
        if (refreshed != null) {
          _registeredSite = refreshed;
          _registered = [
            for (final item in _registered)
              if (item.site.id == refreshed.site.id) refreshed else item
          ];
        }
        if (area != null) _areaLabel = area.areaLabel;
        _busy = false;
      });
    } catch (_) {
      if (mounted && request == _requests) {
        setState(() {
          _error = '기상 정보를 불러오지 못했습니다.';
          _busy = false;
        });
      }
    }
  }

  void _openDetails() {
    Navigator.pushNamed(context, AppRoutes.siteDetail,
        arguments: SiteDetailArgs(
            siteId: _selection?.siteId,
            importedSite: _importedSite,
            pilotLevel: widget.user.pilotLevel));
  }

  Future<void> _focusCurrentLocation() async {
    if (_locating) {
      return;
    }
    if (_positionSubscription != null) {
      if (!_followCurrentLocation && _currentLocation != null) {
        _choose(_currentLocation!, following: true);
      } else {
        setState(() => _followCurrentLocation = false);
      }
      return;
    }
    await _startLocationUpdates();
  }

  Future<void> _startLocationUpdates({bool forceRestart = false}) async {
    if (_positionSubscription != null && !forceRestart) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _locating = true;
      _locationError = null;
    });

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('위치 서비스가 꺼져 있습니다.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw Exception('현재 위치를 보려면 위치 권한이 필요합니다.');
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('위치 권한이 영구적으로 거부되어 설정에서 허용이 필요합니다.');
      }

      await _positionSubscription?.cancel();
      if (!mounted) return;

      final first = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
        ),
      );
      if (!mounted) return;
      _applyPosition(first, moveCamera: true, selectPoint: true);

      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 5,
        ),
      ).listen(
        (position) =>
            _applyPosition(position, moveCamera: _followCurrentLocation),
        onError: (_) {
          if (!mounted) {
            return;
          }
          setState(() {
            _locating = false;
            _locationError = '현재 위치 업데이트가 중단되었습니다.';
          });
        },
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _locating = false;
        _locationError = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _applyPosition(
    Position position, {
    required bool moveCamera,
    bool selectPoint = false,
  }) {
    final point = LatLng(position.latitude, position.longitude);
    if (!mounted) {
      return;
    }
    setState(() {
      _currentLocation = point;
      _locating = false;
      if (selectPoint) _followCurrentLocation = true;
      _locationError = null;
    });
    if (selectPoint) {
      _choose(point, following: true);
    } else if (moveCamera && !_loading && !_failed) {
      _mapController.move(point, _mapController.camera.zoom,
          offset: const Offset(0, 34));
      // Keep the weather pinned to its marker; don't poll on every GPS fix.
      final last = _point;
      if (!_busy &&
          last != null &&
          Geolocator.distanceBetween(last.latitude, last.longitude,
                  point.latitude, point.longitude) >
              250) {
        _choose(point, following: true);
      }
    }
  }

  Widget _tiles({required bool broad}) {
    if (_base != _BaseMap.relief) {
      return buildParaglidingTileLayer(_base == _BaseMap.satellite
          ? ParaglidingMapViewType.satellite
          : ParaglidingMapViewType.standard);
    }
    if (broad) {
      return ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            .54,
            .14,
            .08,
            0,
            54,
            .14,
            .55,
            .08,
            0,
            64,
            .12,
            .28,
            .38,
            0,
            57,
            0,
            0,
            0,
            1,
            0,
          ]),
          child: buildParaglidingTileLayer(ParaglidingMapViewType.satellite));
    }
    return ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          1.17,
          0,
          0,
          0,
          -80,
          0,
          .85,
          0,
          0,
          16,
          0,
          0,
          .85,
          0,
          5,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: TileLayer(
          urlTemplate:
              'https://services.arcgisonline.com/ArcGIS/rest/services/Elevation/World_Hillshade/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.phoneix.paragliding',
          maxNativeZoom: 16,
        ));
  }

  Widget _map() {
    return FlutterMap(
        mapController: _mapController,
        options: MapOptions(
            initialCenter: const LatLng(36.3, 127.8),
            initialZoom: 7.05,
            maxZoom: 19,
            minZoom: 4,
            backgroundColor: const Color(0xffe2efeb),
            interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onTap: (_, p) => _selectPoint(p),
            onPositionChanged: (_, gesture) {
              if (gesture && _followCurrentLocation) {
                setState(() => _followCurrentLocation = false);
              }
            }),
        children: [
          Builder(builder: (ctx) => _tiles(broad: MapCamera.of(ctx).zoom < 9)),
          if (_showZones)
            CircleLayer(circles: [
              for (final r in _registered)
                CircleMarker(
                    point: LatLng(r.metadata.latitude, r.metadata.longitude),
                    radius: r.metadata.flyableRadiusMeters,
                    useRadiusInMeter: true,
                    color:
                        _statusColor(r.advisory.status).withValues(alpha: 0.12),
                    borderColor: _statusColor(r.advisory.status),
                    borderStrokeWidth: 1.4)
            ]),
          LaunchSiteLayer(
              registered: _registered,
              imported: _imported,
              selected: _selection,
              onSelect: _selectSite,
              showZones: _showZones),
          MarkerLayer(markers: [
            if (_point != null && _selection == null)
              Marker(
                  point: _point!,
                  width: 30,
                  height: 30,
                  child: const _MapPointMarker()),
            if (_currentLocation != null)
              Marker(
                  point: _currentLocation!,
                  width: 36,
                  height: 36,
                  child: const _CurrentLocationMarker()),
          ]),
          RichAttributionWidget(
              showFlutterMapAttribution: false,
              attributions: [
                if (_base == _BaseMap.relief)
                  const TextSourceAttribution(
                      'Esri World Imagery · Maxar, Earthstar Geographics. Esri World Hillshade · Esri, Vantor, Airbus DS, USGS, NGA, NASA, CGIAR, N Robinson, NCEAS, NLS, OS, NMA, Geodatastyrelsen, Rijkswaterstaat, GSA, Geoland, FEMA, Intermap, GIS user community')
                else
                  buildParaglidingAttribution(_base == _BaseMap.satellite
                      ? ParaglidingMapViewType.satellite
                      : ParaglidingMapViewType.standard),
              ]),
        ]);
  }

  Future<void> _layers() async {
    await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
                child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final pair in {
                _BaseMap.relief: '지형 · 축소 시 위성',
                _BaseMap.satellite: '위성',
                _BaseMap.standard: '일반'
              }.entries)
                ListTile(
                    title: Text(pair.value),
                    selected: _base == pair.key,
                    trailing:
                        _base == pair.key ? const Icon(Icons.check) : null,
                    onTap: () async {
                      setState(() => _base = pair.key);
                      Navigator.pop(ctx);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString(_mapKey, pair.key.name);
                    }),
              const Divider(),
              SwitchListTile(
                  title: const Text('등록 비행장 참고 구역'),
                  subtitle: const Text('등록된 기준 반경이며 실제 비행 허가 구역과 다릅니다.'),
                  value: _showZones,
                  onChanged: (value) {
                    setState(() => _showZones = value);
                    Navigator.pop(ctx);
                  }),
              ListTile(
                  leading: const Icon(Icons.refresh),
                  title: const Text('전체 새로고침'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _close();
                    unawaited(_load());
                  })
            ]))));
  }

  Widget _search() {
    return Material(
        elevation: 3,
        shadowColor: Colors.black26,
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: _openList,
            child: const SizedBox(
                height: 48,
                child: Row(children: [
                  SizedBox(width: 14),
                  Icon(Icons.search_rounded, color: Color(0xff006d65)),
                  SizedBox(width: 10),
                  Expanded(
                      child: Text('활공장 검색',
                          maxLines: 1,
                          style: TextStyle(
                              color: Color(0xff50696f), fontSize: 14))),
                  VerticalDivider(indent: 13, endIndent: 13),
                  SizedBox(width: 4),
                  Icon(Icons.format_list_bulleted_rounded, size: 19),
                  SizedBox(width: 6),
                  Text('목록',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  SizedBox(width: 15)
                ]))));
  }

  Widget _control(IconData icon, String title, VoidCallback onTap) {
    return Material(
        elevation: 2,
        shadowColor: Colors.black26,
        color: Colors.white,
        shape: const CircleBorder(),
        child: IconButton(
            icon: Icon(icon, size: 21),
            tooltip: title,
            onPressed: onTap,
            constraints: const BoxConstraints.tightFor(width: 42, height: 42)));
  }

  Widget _sheet() {
    final site = _registeredSite;
    final imported = _importedSite;
    final title = site?.site.name ?? imported?.name ?? _areaLabel;
    final favorite = _favorite;
    final saved = favorite != null && _saved.contains(favorite.storageKey);
    final region =
        site == null ? imported?.regionLabel ?? '선택한 좌표' : site.metadata.region;
    final label = site != null ? '등록 비행장' : imported?.siteTypeLabel;
    final target = _point!;
    return Material(
        color: Colors.white,
        elevation: 6,
        shadowColor: Colors.black26,
        clipBehavior: Clip.antiAlias,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        child: Column(children: [
          GestureDetector(
              onVerticalDragEnd: (e) {
                if ((e.primaryVelocity ?? 0) > 170) _close();
              },
              behavior: HitTestBehavior.opaque,
              child: Padding(
                  padding: const EdgeInsets.only(top: 9, bottom: 4),
                  child: Column(children: [
                    Container(
                        height: 4,
                        width: 40,
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: const Color(0xffd6e4e3))),
                    const SizedBox(height: 9),
                    Padding(
                        padding: const EdgeInsets.only(left: 20, right: 5),
                        child: Row(children: [
                          Expanded(
                              child: InkWell(
                                  onTap:
                                      _selection == null ? null : _openDetails,
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 21,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -.5)),
                                        Text(
                                            [region, if (label != null) label]
                                                .join('  ·  '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xff50696f))),
                                      ]))),
                          IconButton(
                              tooltip: '새로고침',
                              onPressed:
                                  _busy ? null : () => _query(force: true),
                              icon:
                                  const Icon(Icons.refresh_rounded, size: 21)),
                          if (favorite != null)
                            IconButton(
                                tooltip: saved ? '즐겨찾기 해제' : '즐겨찾기 추가',
                                icon: Icon(
                                    saved
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    color: saved
                                        ? const Color(0xffd08313)
                                        : const Color(0xff50696f)),
                                onPressed: () => _toggle(favorite)),
                          IconButton(
                              tooltip: '닫기',
                              onPressed: _close,
                              icon: const Icon(Icons.close_rounded, size: 21))
                        ]))
                  ]))),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
              child: SingleChildScrollView(
                  key: ValueKey((
                    target,
                    _selection?.siteId,
                    _selection?.importedSiteSourceId
                  )),
                  padding: const EdgeInsets.fromLTRB(20, 9, 20, 18),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_error != null) Text(_error!),
                        if (_weather != null)
                          WindBriefing(
                              weather: _weather!,
                              forecast: _forecast,
                              loading: _busy)
                        else if (_busy)
                          const Padding(
                              padding: EdgeInsets.only(top: 24),
                              child:
                                  Center(child: Text('선택한 지점의 바람을 확인하고 있어요.'))),
                        if (!_busy || _weather != null) ...[
                          const SizedBox(height: 24),
                          if (_selection != null)
                            SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                    onPressed: _openDetails,
                                    icon: const Icon(Icons.open_in_new_rounded,
                                        size: 18),
                                    label: const Text('사이트 상세'))),
                          if (_currentLocation != null)
                            Text(
                                '현재 위치와 거리  ${formatDistanceMeters(Geolocator.distanceBetween(_currentLocation!.latitude, _currentLocation!.longitude, target.latitude, target.longitude))}'),
                          if (imported != null)
                            Text('풍향 메모  ·  ${imported.preferredWindLabel}',
                                style: const TextStyle(
                                    color: Color(0xff006d65),
                                    fontWeight: FontWeight.w700)),
                          if (site != null) Text(site.metadata.safetyText),
                          const SizedBox(height: 6),
                          const Text('기상 정보는 참고용입니다. 현장 상황과 공역 정보를 별도로 확인하세요.',
                              style: TextStyle(
                                  fontSize: 12, color: Color(0xff50696f))),
                        ]
                      ])))
        ]));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) {
      return Center(
          child: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('지점 목록 다시 불러오기')));
    }
    return SafeArea(
        bottom: false,
        child: LayoutBuilder(builder: (context, bounds) {
          final active = _point != null;
          final side =
              active && bounds.maxWidth >= 650 && bounds.maxHeight < 550;
          final sheetSize =
              active && !side ? math.min(407.0, bounds.maxHeight * .63) : 0.0;
          final sideSize = side ? math.min(390.0, bounds.maxWidth * .48) : 0.0;
          return Stack(children: [
            Positioned.fill(bottom: sheetSize, right: sideSize, child: _map()),
            Positioned(
                top: 12, left: 14, right: sideSize + 14, child: _search()),
            Positioned(
                top: 72,
                right: sideSize + 14,
                child: Column(children: [
                  _control(Icons.layers_outlined, '지도 설정', _layers),
                  if (bounds.maxHeight - sheetSize > 176) ...[
                    const SizedBox(height: 8),
                    _control(
                        _locating
                            ? Icons.more_horiz_rounded
                            : _followCurrentLocation
                                ? Icons.gps_fixed
                                : Icons.my_location,
                        '현재 위치 보기',
                        _focusCurrentLocation),
                  ]
                ])),
            if (!active)
              Positioned(
                  left: 16,
                  right: 16,
                  bottom: 40,
                  child: Material(
                      elevation: 3,
                      shadowColor: Colors.black26,
                      borderRadius: BorderRadius.circular(18),
                      color: Colors.white,
                      child: ListTile(
                          onTap: _openList,
                          leading: const Icon(Icons.paragliding_rounded,
                              color: Color(0xff006d65)),
                          title: const Text('어디에서 비행하시나요?',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                          subtitle: Text(
                              '등록 비행장 ${_registered.length}곳  ·  협회 자료 ${_imported.length}곳'),
                          trailing: const Icon(Icons.chevron_right)))),
            if (active)
              Positioned(
                  right: 0,
                  left: side ? null : 0,
                  bottom: 0,
                  width: side ? sideSize : null,
                  height: side ? bounds.maxHeight : sheetSize,
                  child: _sheet()),
            if (_locationError != null)
              Positioned(
                  left: 12,
                  right: 12,
                  top: 69,
                  child: Material(
                      borderRadius: BorderRadius.circular(14),
                      child: ListTile(
                          title: Text(_locationError!),
                          trailing: IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () =>
                                  setState(() => _locationError = null))))),
          ]);
        }));
  }
}

class _CurrentLocationMarker extends StatelessWidget {
  const _CurrentLocationMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      padding: const EdgeInsets.all(6),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF2563EB),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _MapPointMarker extends StatelessWidget {
  const _MapPointMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF17324D), width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: const Center(
        child: Icon(
          Icons.add_location_alt_rounded,
          size: 16,
          color: Color(0xFF17324D),
        ),
      ),
    );
  }
}

Color _statusColor(KoreaZoneStatus status) {
  return switch (status) {
    KoreaZoneStatus.flyable => const Color(0xFF2A9D8F),
    KoreaZoneStatus.caution => const Color(0xFFE9C46A),
    KoreaZoneStatus.confirmationRequired => const Color(0xFFE76F51),
    KoreaZoneStatus.potentiallyRestricted => const Color(0xFF8B5CF6),
  };
}
