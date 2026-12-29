import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../core/kmz_site_catalog.dart';
import '../core/korea_flight_guide.dart';
import '../core/korea_weather_map_service.dart';

const _green = Color(0xFF006D65);
const _ink = Color(0xFF0F2D34);
const _orange = Color(0xFFF97043);

class LaunchSiteLayer extends StatelessWidget {
  const LaunchSiteLayer({
    super.key,
    required this.registered,
    required this.imported,
    required this.selected,
    required this.onSelect,
    required this.showZones,
  });

  final List<KoreaSiteMapSnapshot> registered;
  final List<ImportedParaglidingSite> imported;
  final MapSiteSelection? selected;
  final ValueChanged<MapSiteSelection> onSelect;
  final bool showZones;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final controller = MapController.of(context);
    final size = camera.nonRotatedSize;
    if (size.x <= 0 || size.y <= 0) return const SizedBox.shrink();
    final viewport = Rect.fromLTWH(0, 0, size.x, size.y);
    final sites = <_Site>[];

    void add(LatLng location, String name, MapSiteSelection id, bool active,
        Color color) {
      final point = camera.latLngToScreenPoint(location);
      final offset = Offset(point.x, point.y);
      if (viewport.inflate(16).contains(offset)) {
        sites.add(_Site(location, offset, name, id, active, color));
      }
    }

    for (final entry in registered) {
      final site = entry.site;
      final meta = entry.metadata;
      add(
        LatLng(meta.latitude, meta.longitude),
        site.name,
        MapSiteSelection.registered(site.id),
        selected?.matchesRegistered(site.id) ?? false,
        showZones ? _zoneColor(entry.advisory.status) : _ink,
      );
    }
    for (final site in imported) {
      if (!site.hasCoordinate) continue;
      add(
        LatLng(site.latitude, site.longitude),
        site.name,
        MapSiteSelection.imported(site.sourceId),
        selected?.matchesImported(site.sourceId) ?? false,
        _green,
      );
    }

    // Anchor groups at real sites, with the current selection first.
    final groups = <List<_Site>>[];
    final spacing = camera.zoom < 8
        ? 50.0
        : camera.zoom < 10
            ? 42.0
            : 32.0;
    for (final site in [
      ...sites.where((s) => s.active),
      ...sites.where((s) => !s.active),
    ]) {
      List<_Site>? closest;
      var distance = spacing;
      for (final group in groups) {
        final d = (group.first.offset - site.offset).distance;
        if (d < distance) {
          closest = group;
          distance = d;
        }
      }
      if (closest == null) {
        groups.add([site]);
      } else {
        closest.add(site);
      }
    }

    final occupied = [
      for (final group in groups)
        Rect.fromCircle(center: group.first.offset, radius: 17),
    ];
    final layers = <Widget>[];
    for (final group in groups) {
      final site = group.first;
      final active = site.active;
      final clustered = group.length > 1;
      final major = site.id.isRegistered;

      void tap() {
        if (!clustered) {
          onSelect(site.id);
          return;
        }
        final limit = math.min(camera.maxZoom ?? 18.0, 18.0);
        if (camera.zoom < limit) {
          controller.move(site.location, math.min(camera.zoom + 2, limit));
        } else {
          _chooseSite(context, group);
        }
      }

      final hitSize = active ? 42.0 : 32.0;
      final diameter = active
          ? 21.0
          : clustered
              ? 29.0
              : major
                  ? 20.0
                  : 14.0;
      layers.add(
        Positioned.fromRect(
          rect: Rect.fromCenter(
            center: site.offset,
            width: hitSize,
            height: hitSize,
          ),
          child: Semantics(
            button: true,
            label: clustered ? '주변 활공장 ${group.length}곳' : site.name,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: tap,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? const Color(0x40F97043) : Colors.transparent,
                ),
                child: Center(
                  child: Container(
                    width: diameter,
                    height: diameter,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active ? _orange : site.color,
                      border: Border.all(color: Colors.white, width: 2.2),
                      boxShadow: const [
                        BoxShadow(color: Color(0x430F2D34), blurRadius: 5),
                      ],
                    ),
                    child: active || major && !clustered
                        ? const Icon(Icons.circle, size: 7, color: Colors.white)
                        : clustered
                            ? FittedBox(
                                child: Text(
                                  '${group.length}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: site.color.computeLuminance() > 0.4
                                        ? _ink
                                        : Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      if (!active && (clustered || camera.zoom < (major ? 9 : 10.8))) {
        continue;
      }
      final width = (site.name.runes.length * 12.5 + (active ? 41 : 17))
          .clamp(58.0, 164.0)
          .toDouble();
      final height = active ? 34.0 : 28.0;
      final p = site.offset;
      final above = Rect.fromLTWH(
        p.dx - width / 2,
        p.dy - height - 22,
        width,
        height,
      );
      final left =
          Rect.fromLTWH(p.dx - width - 19, p.dy - height / 2, width, height);
      final right = Rect.fromLTWH(p.dx + 19, p.dy - height / 2, width, height);
      final below = Rect.fromLTWH(p.dx - width / 2, p.dy + 22, width, height);
      final candidates =
          active ? [above, left, right, below] : [left, right, above, below];
      for (final rect in candidates) {
        if (!viewport.contains(rect.topLeft) ||
            !viewport.contains(rect.bottomRight) ||
            occupied.any((other) => rect.inflate(1).overlaps(other))) {
          continue;
        }
        occupied.add(rect.inflate(3));
        layers.add(
          Positioned.fromRect(
            rect: rect,
            child: GestureDetector(
              onTap: () => onSelect(site.id),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: active ? _ink : Colors.white,
                  boxShadow: const [
                    BoxShadow(color: Color(0x280F2D34), blurRadius: 6),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (active) ...[
                        const Icon(Icons.paragliding_rounded,
                            size: 16, color: Color(0xFF79ECD1)),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          site.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            color: active ? Colors.white : _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        break;
      }
    }
    return SizedBox.expand(child: Stack(children: layers));
  }

  Future<void> _chooseSite(BuildContext context, List<_Site> group) async {
    final id = await showModalBottomSheet<MapSiteSelection>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final site in group)
              ListTile(
                title: Text(site.name),
                onTap: () => Navigator.pop(sheet, site.id),
              ),
          ],
        ),
      ),
    );
    if (context.mounted && id != null) onSelect(id);
  }
}

class _Site {
  const _Site(
      this.location, this.offset, this.name, this.id, this.active, this.color);

  final LatLng location;
  final Offset offset;
  final String name;
  final MapSiteSelection id;
  final bool active;
  final Color color;
}

Color _zoneColor(KoreaZoneStatus status) => switch (status) {
      KoreaZoneStatus.flyable => const Color(0xFF2A9D8F),
      KoreaZoneStatus.caution => const Color(0xFFE9C46A),
      KoreaZoneStatus.confirmationRequired => const Color(0xFFE76F51),
      KoreaZoneStatus.potentiallyRestricted => const Color(0xFF8B5CF6),
    };
