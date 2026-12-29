import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:paragliding_mvp_frontend/core/kmz_site_catalog.dart';
import 'package:paragliding_mvp_frontend/core/korea_weather_map_service.dart';
import 'package:paragliding_mvp_frontend/core/live_weather_service.dart';
import 'package:paragliding_mvp_frontend/models/app_models.dart';

class _FakeLiveWeatherService extends LiveWeatherService {
  _FakeLiveWeatherService({
    required this.snapshots,
    required this.forecasts,
  });

  final List<LiveWeatherSnapshot> snapshots;
  final List<List<LiveWeatherForecastItem>> forecasts;
  int weatherCalls = 0;
  SiteSummary? lastWeatherSite;
  SiteSummary? lastForecastSite;
  int areaLabelCalls = 0;
  int forecastCalls = 0;

  @override
  Future<LiveWeatherSnapshot> getCurrentWeather({
    required double latitude,
    required double longitude,
    SiteSummary? selectedSite,
  }) async {
    weatherCalls += 1;
    lastWeatherSite = selectedSite;
    final index = weatherCalls - 1;
    return snapshots[index < snapshots.length ? index : snapshots.length - 1];
  }

  @override
  Future<List<LiveWeatherForecastItem>> getShortTermForecast({
    required double latitude,
    required double longitude,
    SiteSummary? selectedSite,
    int count = 6,
  }) async {
    forecastCalls += 1;
    lastForecastSite = selectedSite;
    final index = forecastCalls - 1;
    return forecasts[index < forecasts.length ? index : forecasts.length - 1];
  }

  @override
  Future<String?> resolveAreaLabel({
    required double latitude,
    required double longitude,
  }) async {
    areaLabelCalls += 1;
    return '경기 양평';
  }

  @override
  void dispose() {}
}

void main() {
  LiveWeatherSnapshot buildSnapshot(int hour) {
    return LiveWeatherSnapshot(
      observedAt: DateTime(2026, 3, 31, hour),
      temperatureCelsius: 12.0 + hour,
      windSpeedMps: 4.0 + hour,
      windDirection: 200 + hour,
      summary: '테스트 날씨 $hour',
      sourceLabel: '테스트',
    );
  }

  List<LiveWeatherForecastItem> buildForecast(int startHour) {
    return List.generate(
      3,
      (index) => LiveWeatherForecastItem(
        time: DateTime(2026, 3, 31, startHour + index),
        temperatureCelsius: 10 + index.toDouble(),
        windSpeedMps: 3 + index.toDouble(),
        windDirection: 180 + (index * 10),
        precipitationMm: index == 0 ? 0 : 0.1 * index,
      ),
    );
  }

  SiteSummary buildSite() {
    return SiteSummary(
      id: 1,
      name: '양평 패러밸리',
      region: '경기 양평',
      difficulty: 'beginner',
      shortDescription: '테스트 비행장',
      beginnerAllowed: true,
      weather: WeatherSnapshot(
        observedAt: DateTime(2026, 3, 31, 9),
        averageWindSpeed: 4.1,
        windDirection: 215,
        gustSpeed: 6.2,
        summary: '기본 요약',
        hourlyForecast: const [],
      ),
      assessment: const Assessment(
        score: 90,
        status: FlightStatus.good,
        reasons: ['테스트'],
        summaryText: '비행 가능',
      ),
    );
  }

  group('한국 지도 날씨 서비스', () {
    test('등록 비행장과 가깝더라도 선택한 좌표에 다른 지점의 날씨를 대입하지 않는다', () async {
      final fake = _FakeLiveWeatherService(
        snapshots: [buildSnapshot(10), buildSnapshot(11), buildSnapshot(12)],
        forecasts: [buildForecast(11), buildForecast(12)],
      );
      final service = KoreaWeatherMapService(liveWeatherService: fake);
      final sites = await service.loadSiteSnapshots([buildSite()]);
      expect(fake.lastWeatherSite?.id, 1);

      for (final lat in [37.5401, 37.5402]) {
        final area = await service.loadAreaWeather(
          latitude: lat,
          longitude: 127.51,
          siteSnapshots: sites,
        );
        expect(area.latitude, lat);
        expect(area.nearbySite?.site.id, 1);
        expect(fake.lastWeatherSite, isNull);
        await service.loadShortTermForecast(
          latitude: lat,
          longitude: 127.51,
          selectedSite: area.nearbySite?.site,
        );
        expect(fake.lastForecastSite, isNull);
      }
      expect(fake.weatherCalls, 3);
      expect(fake.forecastCalls, 2);
      final metadata = sites.single.metadata;
      await service.loadShortTermForecast(
        latitude: metadata.latitude,
        longitude: metadata.longitude,
        selectedSite: sites.single.site,
      );
      expect(fake.lastForecastSite, sites.single.site);
    });

    test('실황 응답의 누락된 바람과 요약을 등록 비행장의 정보로 채우지 않는다', () async {
      final service = LiveWeatherService(
        client: MockClient((_) async => http.Response(
              '{"current_weather":{"time":"2026-03-31T10:00",'
              '"temperature":11,"weathercode":3}}',
              200,
            )),
      );
      addTearDown(service.dispose);
      final weather = await service.getCurrentWeather(
        latitude: 37.542,
        longitude: 127.5168,
        selectedSite: buildSite(),
      );
      expect(weather.isFallback, isFalse);
      expect(weather.temperatureCelsius, 11);
      expect(weather.windSpeedMps, isNull);
      expect(weather.windDirection, isNull);
      expect(weather.summary, '흐림');
    });

    test('실황이 비어 있으면 등록 지점의 대체 자료임을 명시한다', () async {
      final service = LiveWeatherService(
        client: MockClient(
            (_) async => http.Response('{"current_weather":{}}', 200)),
      );
      addTearDown(service.dispose);
      final weather = await service.getCurrentWeather(
        latitude: 37.542,
        longitude: 127.5168,
        selectedSite: buildSite(),
      );
      expect(weather.isFallback, isTrue);
      expect(weather.windSpeedMps, 4.1);
    });

    test('예보에서 북풍 0도와 빈 풍향을 구분하고 결측은 변화량 계산에서 제외한다', () async {
      final now = DateTime.now();
      final response = jsonEncode({
        'hourly': {
          'time': [
            for (var i = 1; i <= 4; i++)
              now.add(Duration(hours: i)).toIso8601String(),
          ],
          'wind_direction_10m': [180, null, 170, 0],
        },
      });
      final service = LiveWeatherService(
        client: MockClient((_) async => http.Response(response, 200)),
      );
      addTearDown(service.dispose);
      final items = await service.getShortTermForecast(
        latitude: 37.54,
        longitude: 127.51,
      );
      expect(items[1].windDirection, isNull);
      expect(items[3].windDirection, 0);
      expect(service.windDirectionShiftDegrees(items.take(3).toList()), 10);
    });

    test('협회 지점에 현재 풍향이 없으면 예보로 대체하거나 양호로 표시하지 않는다', () {
      const site = ImportedParaglidingSite(
        sourceId: 'test',
        order: 0,
        name: '테스트 이륙장',
        regionHint: '경기',
        latitude: 37.54,
        longitude: 127.51,
        siteType: ImportedParaglidingSiteType.takeoff,
        summaryLine: '',
        descriptionText: '',
      );
      final now = DateTime(2026, 12, 29, 14);
      final summary = site.toSiteSummary(
        weather: LiveWeatherSnapshot(
          observedAt: now,
          windSpeedMps: 2,
          summary: '',
          sourceLabel: 'test',
        ),
        forecast: [
          LiveWeatherForecastItem(time: now, windDirection: 0),
          LiveWeatherForecastItem(time: now.add(const Duration(hours: 1))),
        ],
      );
      expect(summary.weather.windDirection, isNull);
      expect(summary.weather.hourlyForecast.first.windDirection, 0);
      expect(summary.weather.hourlyForecast.last.windDirection, isNull);
      expect(summary.assessment.status, FlightStatus.caution);
    });

    testWidgets('응답이 늦어도 대체 자료 없는 지점은 수치 없이 반환한다', (tester) async {
      final service = LiveWeatherService(
        client: MockClient((_) => Completer<http.Response>().future),
      );
      addTearDown(service.dispose);
      final pending = service.getCurrentWeather(
        latitude: 37.54,
        longitude: 127.51,
      );
      await tester.pump(const Duration(seconds: 7));
      final weather = await pending;
      expect(weather.isFallback, isTrue);
      expect(weather.windSpeedMps, isNull);
      expect(weather.windDirection, isNull);
    });

    test('강제 새로고침은 사이트 캐시를 우회한다', () async {
      final fakeService = _FakeLiveWeatherService(
        snapshots: [
          buildSnapshot(10),
          buildSnapshot(11),
        ],
        forecasts: [
          buildForecast(10),
        ],
      );
      final service = KoreaWeatherMapService(liveWeatherService: fakeService);
      final site = buildSite();

      final first = await service.loadSiteSnapshots([site]);
      final second = await service.loadSiteSnapshots([site]);
      final third = await service.loadSiteSnapshots([site], forceRefresh: true);

      expect(first.single.weather.observedAt.hour, 10);
      expect(second.single.weather.observedAt.hour, 10);
      expect(third.single.weather.observedAt.hour, 11);
      expect(fakeService.weatherCalls, 2);
    });

    test('강제 새로고침은 지역 캐시를 우회한다', () async {
      final fakeService = _FakeLiveWeatherService(
        snapshots: [
          buildSnapshot(12),
          buildSnapshot(13),
        ],
        forecasts: [
          buildForecast(12),
        ],
      );
      final service = KoreaWeatherMapService(liveWeatherService: fakeService);
      final siteSnapshots = await service.loadSiteSnapshots([buildSite()]);

      final first = await service.loadAreaWeather(
        latitude: 37.54,
        longitude: 127.51,
        siteSnapshots: siteSnapshots,
      );
      final second = await service.loadAreaWeather(
        latitude: 37.54,
        longitude: 127.51,
        siteSnapshots: siteSnapshots,
      );
      final third = await service.loadAreaWeather(
        latitude: 37.54,
        longitude: 127.51,
        siteSnapshots: siteSnapshots,
        forceRefresh: true,
      );

      expect(first.weather.observedAt.hour, 13);
      expect(second.weather.observedAt.hour, 13);
      expect(third.weather.observedAt.hour, 13);
      expect(fakeService.weatherCalls, 3);
      expect(fakeService.areaLabelCalls, 2);
    });

    test('강제 새로고침은 단기 예보 캐시를 우회한다', () async {
      final fakeService = _FakeLiveWeatherService(
        snapshots: [
          buildSnapshot(14),
        ],
        forecasts: [
          buildForecast(14),
          buildForecast(17),
        ],
      );
      final service = KoreaWeatherMapService(liveWeatherService: fakeService);
      final site = buildSite();

      final first = await service.loadShortTermForecast(
        latitude: 37.54,
        longitude: 127.51,
        selectedSite: site,
      );
      final second = await service.loadShortTermForecast(
        latitude: 37.54,
        longitude: 127.51,
        selectedSite: site,
      );
      final third = await service.loadShortTermForecast(
        latitude: 37.54,
        longitude: 127.51,
        selectedSite: site,
        forceRefresh: true,
      );

      expect(first.first.time.hour, 14);
      expect(second.first.time.hour, 14);
      expect(third.first.time.hour, 17);
      expect(fakeService.forecastCalls, 2);
    });
  });
}
