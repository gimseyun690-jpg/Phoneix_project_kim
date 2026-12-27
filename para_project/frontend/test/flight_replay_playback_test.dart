import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paragliding_mvp_frontend/core/flight_analysis_summary.dart';
import 'package:paragliding_mvp_frontend/core/map_view_type.dart';
import 'package:paragliding_mvp_frontend/models/app_models.dart';
import 'package:paragliding_mvp_frontend/widgets/flight_analysis_replay_section.dart';

void main() {
  testWidgets(
    '마지막 구간에서 일시정지 후 이어 재생하고 끝에서는 처음부터 재생한다',
    (tester) async {
      final detail = _sparseFlight();
      final controller = MapController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlightAnalysisReplaySection(
              detail: detail,
              summary: FlightAnalysisSummary.fromDetail(detail),
              siteMetadata: null,
              selectedMoment: null,
              onFocusMoment: (_) {},
              mapController: controller,
              mapViewType: ParaglidingMapViewType.standard,
              onMapViewTypeChanged: (_) {},
              fullscreen: true,
              // 데스크톱의 3D 대체 화면에서 지도 요청 없이 조작부를 검사한다.
              startInThreeD: true,
            ),
          ),
        ),
      );

      final play = find.byIcon(Icons.play_arrow_rounded);
      final pause = find.byIcon(Icons.pause_rounded);
      Slider slider() => tester.widget<Slider>(find.byType(Slider));

      slider().onChanged!(0.97);
      await tester.pump();
      await tester.tap(play);
      await tester.pump();
      expect(slider().value, 0.97);
      await tester.tap(pause);
      await tester.pump(const Duration(seconds: 1));
      expect(play, findsOneWidget);
      expect(slider().value, 0.97);

      await tester.tap(play);
      await tester.pump();
      expect(pause, findsOneWidget);
      expect(slider().value, 0.97);
      slider().onChanged!(1);
      await tester.pump();
      expect(play, findsOneWidget);
      expect(slider().value, 1);

      await tester.tap(play);
      await tester.pump();
      expect(pause, findsOneWidget);
      expect(slider().value, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}

FlightSessionDetail _sparseFlight() {
  final start = DateTime(2026, 4, 1, 9);
  final end = start.add(const Duration(seconds: 100));
  return FlightSessionDetail(
    session: FlightSession(
      id: 'session',
      userId: 1,
      startedAt: start,
      endedAt: end,
      status: FlightSessionStatus.completed,
      durationSeconds: 100,
      totalDistanceMeters: 900,
      minAltitudeMeters: 300,
      maxAltitudeMeters: 400,
      avgSpeedMps: 9,
      maxSpeedMps: 10,
      trackPointCount: 3,
      pausedDurationSeconds: 0,
      createdAt: start,
      updatedAt: end,
    ),
    points: [
      for (final t in [0, 80, 100])
        FlightTrackPoint(
          id: 'point-$t',
          sessionId: 'session',
          timestamp: start.add(Duration(seconds: t)),
          latitude: 36.6,
          longitude: 128.1 + t / 10000,
          altitude: 400.0 - t,
        ),
    ],
  );
}
