import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paragliding_mvp_frontend/core/live_weather_service.dart';
import 'package:paragliding_mvp_frontend/widgets/wind_briefing.dart';
import 'package:paragliding_mvp_frontend/widgets/wind_compass.dart';

void main() {
  final clock = DateTime(2026, 12, 27, 18, 35);
  final weather = LiveWeatherSnapshot(
      observedAt: clock,
      summary: '',
      sourceLabel: 'Open-Meteo',
      windDirection: 117,
      windSpeedMps: .9,
      temperatureCelsius: -6.3);
  LiveWeatherForecastItem hour(int h, int? direction,
          {bool fallback = false}) =>
      LiveWeatherForecastItem(
          time: DateTime(2026, 12, 27, h),
          windSpeedMps: 1.1,
          windDirection: direction,
          temperatureCelsius: -6.1,
          gustSpeedMps: 2.7,
          isFallback: fallback);
  Future<void> render(WidgetTester tester, List<LiveWeatherForecastItem> items,
          {LiveWeatherSnapshot? current}) =>
      tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Center(
                  child: SizedBox(
                      width: 280,
                      child: WindBriefing(
                          weather: current ?? weather,
                          forecast: items,
                          clock: clock,
                          loading: false))))));
  double? needle(WidgetTester tester) =>
      tester.widget<WindCompass>(find.byType(WindCompass)).direction;
  testWidgets('현재와 다음 세 시간의 바람을 비교하고 선택 시 풍향계와 돌풍을 바꾼다', (tester) async {
    await render(tester, [
      hour(18, 20),
      hour(19, 127),
      hour(20, 108),
      hour(21, 84),
      hour(22, 0)
    ]);
    expect(needle(tester), 117);
    expect(find.text('19시 남동풍 → 20시 동풍'), findsOneWidget);
    expect(find.text('18시'), findsNothing);
    expect(find.text('22시'), findsNothing);
    await tester.tap(find.text('20시'));
    await tester.pumpAndSettle();
    expect(needle(tester), 108);
    expect(find.textContaining('2.7m/s'), findsOneWidget);
    expect(find.textContaining('-6.1°C'), findsOneWidget);
    await tester.tap(find.text('현재'));
    await tester.pumpAndSettle();
    expect(needle(tester), 117);
    expect(tester.takeException(), isNull);
  });
  testWidgets('지점 전환 시 시각 선택 초기화와 대체 예보 제외', (tester) async {
    await render(tester, [hour(19, 0)]);
    await tester.tap(find.text('19시'));
    await tester.pumpAndSettle();
    expect(needle(tester), 0);
    await render(tester, [hour(19, 192, fallback: true)],
        current: LiveWeatherSnapshot(
            observedAt: clock,
            sourceLabel: '등록 비행장 참고',
            summary: '',
            isFallback: true,
            windSpeedMps: 3.6,
            windDirection: 35));
    expect(needle(tester), 35);
    expect(find.text('등록 자료 · 실황 아님'), findsOneWidget);
    expect(find.text('19시'), findsNothing);
    expect(find.text('시간별 예보를 받지 못했습니다.'), findsOneWidget);
  });
  testWidgets('풍향 누락을 현재 값이나 북풍으로 바꾸지 않는다', (tester) async {
    await render(tester, [hour(19, null)]);
    await tester.tap(find.text('19시'));
    await tester.pumpAndSettle();
    expect(needle(tester), isNull);
    expect(find.text('풍향 미수신'), findsOneWidget);
  });
}
