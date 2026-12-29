import 'package:flutter/material.dart';
import '../core/live_weather_service.dart';
import '../core/utils.dart';
import 'wind_compass.dart';

const _teal = Color(0xff006D65);
const _soft = Color(0xff50696f);

String _bearing(int? direction) => direction == null
    ? '—'
    : formatHeading(direction.toDouble()).split(' ').last;
String _speed(double? value) => value?.toStringAsFixed(1) ?? '—';

/// Forecasts from a saved site have synthetic timestamps. Keep them separate
/// from the actual timeline, and never label them as upcoming hours.
class WindBriefing extends StatefulWidget {
  const WindBriefing(
      {super.key,
      required this.weather,
      required this.forecast,
      required this.loading,
      this.clock});
  final LiveWeatherSnapshot weather;
  final List<LiveWeatherForecastItem> forecast;
  final bool loading;
  final DateTime? clock;
  @override
  State<WindBriefing> createState() => _WindBriefingState();
}

class _WindBriefingState extends State<WindBriefing> {
  DateTime? _selected;
  @override
  void didUpdateWidget(WindBriefing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weather != widget.weather ||
        oldWidget.forecast != widget.forecast) {
      _selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.weather;
    final now = widget.clock ?? DateTime.now();
    final upcoming = widget.forecast
        .where((f) => !f.isFallback && f.time.isAfter(now))
        .take(3)
        .toList();
    final slots = <LiveWeatherForecastItem?>[null, ...upcoming];
    final selected = upcoming.where((f) => f.time == _selected).firstOrNull;
    final temp = selected == null
        ? live.temperatureCelsius
        : selected.temperatureCelsius;
    final speed = selected == null ? live.windSpeedMps : selected.windSpeedMps;
    int? direction(LiveWeatherForecastItem? f) =>
        f == null ? live.windDirection : f.windDirection;
    final dir = direction(selected);
    final fallback = selected == null && live.isFallback;
    final unavailable =
        fallback && speed == null && dir == null && temp == null;
    final heading = selected != null
        ? '${formatTime(selected.time)} 바람 예보'
        : unavailable
            ? '현재 날씨 미수신'
            : fallback
                ? '등록 자료 · 실황 아님'
                : '현재 바람  ·  ${formatTime(live.observedAt)}';
    final source = fallback
        ? (unavailable
            ? '현재 위치의 기상 자료를 받지 못했습니다.'
            : '등록된 참고값입니다. 현재 예보와 구분해 주세요.')
        : selected != null
            ? 'Open-Meteo  ·  ${formatDateTime(selected.time)} 예보'
            : 'Open-Meteo  ·  ${formatDateTime(live.observedAt)} 기준';
    String? change;
    for (int i = 1; i < upcoming.length; i++) {
      final a = upcoming[i - 1], b = upcoming[i];
      if (a.windDirection == null || b.windDirection == null) continue;
      final start = _bearing(a.windDirection), end = _bearing(b.windDirection);
      if (start != end) {
        change = '${a.time.hour}시 $start풍 → ${b.time.hour}시 $end풍';
        break;
      }
    }
    if (change == null &&
        upcoming.length > 1 &&
        upcoming.every((f) => f.windDirection != null && f.windSpeedMps != null)) {
      final speeds = upcoming.map((f) => f.windSpeedMps!).toList()..sort();
      final range = speeds.first == speeds.last
          ? _speed(speeds.first)
          : '${_speed(speeds.first)}–${_speed(speeds.last)}';
      change =
          '${upcoming.first.time.hour}시~${upcoming.last.time.hour}시  ${_bearing(upcoming.first.windDirection)}풍  ·  $range m/s';
    }
    final gust = selected?.gustSpeedMps;
    final forecastMissing = upcoming.isEmpty && !widget.loading;
    final note = forecastMissing
        ? '시간별 예보를 받지 못했습니다.'
        : change ??
            (upcoming.isEmpty
                ? '시간별 예보를 불러오는 중입니다.'
                : '시간을 누르면 풍향계와 기온이 바뀝니다.');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(heading,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: fallback ? const Color(0xff945018) : _teal)),
          const SizedBox(height: 3),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(_speed(speed),
                        style: const TextStyle(
                            fontSize: 44,
                            height: 1.14,
                            letterSpacing: -1.6,
                            fontWeight: FontWeight.w800)),
                    const Text('  m/s',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: _soft))
                  ])),
          const SizedBox(height: 5),
          Wrap(spacing: 9, children: [
            Text(dir == null ? '풍향 미수신' : '${_bearing(dir)}풍  $dir°',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            if (temp != null)
              Text('·   ${formatTemperature(temp)}',
                  style: const TextStyle(fontSize: 15, color: _soft))
          ]),
        ])),
        Tooltip(
            message: '주황색 바늘은 바람이 불어오는 방향입니다.',
            child: WindCompass(
                direction: dir?.toDouble(),
                size: MediaQuery.sizeOf(context).width < 350 ? 88 : 104)),
      ]),
      const SizedBox(height: 12),
      const Divider(height: 1, color: Color(0xffdce8e6)),
      const SizedBox(height: 12),
      Row(children: [
        const Expanded(
            child: Text('시간별 바람',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        Text(gust != null ? '돌풍  ${formatSpeedMps(gust)}' : '풍속 단위  m/s',
            style: const TextStyle(fontSize: 12, color: _soft))
      ]),
      const SizedBox(height: 9),
      Row(children: [
        const SizedBox(
            width: 36,
            child: _Values(
                label: '시간', speed: '풍속', direction: '풍향', legend: true)),
        for (final item in slots)
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Semantics(
                      selected: item == selected,
                      button: true,
                      child: Material(
                          borderRadius: BorderRadius.circular(13),
                          color: item == selected
                              ? const Color(0xff005f5c)
                              : const Color(0xfff0f5f5),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                              onTap: () =>
                                  setState(() => _selected = item?.time),
                              child: _Values(
                                  label: item == null
                                      ? (live.isFallback ? '참고' : '현재')
                                      : '${item.time.hour}시',
                                  speed: _speed(item == null
                                      ? live.windSpeedMps
                                      : item.windSpeedMps),
                                  direction: _bearing(direction(item)),
                                  active: item == selected)))))),
        if (slots.length < 4) Spacer(flex: 4 - slots.length)
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Icon(forecastMissing ? Icons.cloud_off_outlined : Icons.air_rounded,
            color: _teal, size: 19),
        const SizedBox(width: 7),
        Expanded(
            child: Text(note,
                style: const TextStyle(
                    color: _teal, fontSize: 13, fontWeight: FontWeight.w700)))
      ]),
      const SizedBox(height: 5),
      Text(
          [source, if (selected?.summaryText != null) selected!.summaryText!]
              .join('  ·  '),
          style: const TextStyle(color: _soft, fontSize: 11.5)),
    ]);
  }
}

class _Values extends StatelessWidget {
  const _Values(
      {required this.label,
      required this.speed,
      required this.direction,
      this.legend = false,
      this.active = false});
  final String label, speed, direction;
  final bool legend, active;
  @override
  Widget build(BuildContext context) {
    Widget row(String s, double size, double height) => SizedBox(
        height: height,
        child: Align(
            alignment: legend ? Alignment.centerLeft : Alignment.center,
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(s,
                    style: TextStyle(
                        fontSize: legend ? 12 : size,
                        color: active
                            ? Colors.white
                            : legend
                                ? _soft
                                : const Color(0xff0f2d34),
                        fontWeight:
                            legend ? FontWeight.w500 : FontWeight.w700)))));
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Column(children: [
          row(label, 13, 21),
          row(speed, 20, 30),
          row(direction, 13, 21)
        ]));
  }
}
