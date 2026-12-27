import 'package:flutter_test/flutter_test.dart';

import 'package:paragliding_mvp_frontend/core/flight_analysis_replay.dart';
import 'package:paragliding_mvp_frontend/models/app_models.dart';

void main() {
  group('FlightReplayData', () {
    test('실제 기록 점을 바탕으로 진행률과 최고 고도 지점을 계산한다', () {
      final replay = FlightReplayData.fromPoints([
        _point(
          index: 0,
          latitude: 36.6000,
          longitude: 128.1000,
          altitude: 120,
          timestamp: DateTime(2026, 4, 1, 9, 0, 0),
          speed: 0,
        ),
        _point(
          index: 1,
          latitude: 36.6004,
          longitude: 128.1003,
          altitude: 145,
          timestamp: DateTime(2026, 4, 1, 9, 1, 0),
          speed: 4.8,
        ),
        _point(
          index: 2,
          latitude: 36.6010,
          longitude: 128.1010,
          altitude: 265,
          timestamp: DateTime(2026, 4, 1, 9, 2, 0),
          speed: 7.4,
        ),
        _point(
          index: 3,
          latitude: 36.6015,
          longitude: 128.1014,
          altitude: 190,
          timestamp: DateTime(2026, 4, 1, 9, 3, 0),
          speed: 5.4,
        ),
        _point(
          index: 4,
          latitude: 36.6020,
          longitude: 128.1020,
          altitude: 160,
          timestamp: DateTime(2026, 4, 1, 9, 4, 0),
          speed: 2.2,
        ),
      ]);

      expect(replay.frames, hasLength(5));
      expect(replay.totalDuration, const Duration(minutes: 4));
      expect(replay.totalDistanceMeters, greaterThan(0));
      expect(replay.frames.first.progress, 0);
      expect(replay.frames.last.progress, 1);
      expect(replay.highestFrameIndex, 2);
      expect(replay.highestFrame?.sourceIndex, 2);
      expect(replay.frames[2].displayAltitudeMeters, lessThan(265));
      expect(replay.frames[2].displayAltitudeMeters, greaterThan(170));
      expect(replay.frames.first.elapsedDuration, Duration.zero);
      expect(replay.frames.last.elapsedDuration, const Duration(minutes: 4));
      expect(replay.frames.first.altitudeFromStartMeters, closeTo(0, 0.1));
      expect(replay.frames[2].altitudeFromStartMeters, greaterThan(40));
      expect(replay.frames[2].verticalSpeedMps, greaterThan(0));
      expect(replay.takeoffFrameIndex, greaterThanOrEqualTo(1));
      expect(replay.landingFrameIndex, lessThan(replay.frames.length));
    });

    test('재생 시각과 진행률로 가까운 프레임을 찾는다', () {
      final replay = FlightReplayData.fromPoints([
        _point(
          index: 0,
          latitude: 37.0000,
          longitude: 127.0000,
          altitude: 110,
          timestamp: DateTime(2026, 4, 1, 10, 0, 0),
        ),
        _point(
          index: 1,
          latitude: 37.0005,
          longitude: 127.0005,
          altitude: 125,
          timestamp: DateTime(2026, 4, 1, 10, 0, 30),
        ),
        _point(
          index: 2,
          latitude: 37.0010,
          longitude: 127.0010,
          altitude: 140,
          timestamp: DateTime(2026, 4, 1, 10, 1, 0),
        ),
      ]);

      expect(
        replay.nearestFrameIndex(DateTime(2026, 4, 1, 10, 0, 28)),
        1,
      );
      expect(replay.indexForProgress(0.49), 1);
      expect(replay.indexForProgress(1.0), 2);
    });

    test('진행률 기반 보간 프레임으로 재생 위치를 부드럽게 계산한다', () {
      final replay = FlightReplayData.fromPoints([
        _point(
          index: 0,
          latitude: 37.0000,
          longitude: 127.0000,
          altitude: 100,
          timestamp: DateTime(2026, 4, 1, 10, 0, 0),
          speed: 2.0,
        ),
        _point(
          index: 1,
          latitude: 37.0010,
          longitude: 127.0010,
          altitude: 140,
          timestamp: DateTime(2026, 4, 1, 10, 1, 0),
          speed: 4.0,
        ),
        _point(
          index: 2,
          latitude: 37.0020,
          longitude: 127.0020,
          altitude: 180,
          timestamp: DateTime(2026, 4, 1, 10, 2, 0),
          speed: 6.0,
        ),
      ]);

      final sampled = replay.sampleFrameForProgress(0.25);

      expect(sampled.timestamp, DateTime(2026, 4, 1, 10, 0, 30));
      expect(sampled.latitude, closeTo(37.0005, 0.0001));
      expect(sampled.longitude, closeTo(127.0005, 0.0001));
      expect(sampled.altitudeMeters, closeTo(120, 0.5));
      expect(sampled.speedMps, closeTo(3.0, 0.1));
      expect(sampled.progress, closeTo(0.25, 0.01));
    });

    test('지속 상승 구간을 써멀 추정으로 묶는다', () {
      final replay = FlightReplayData.fromPoints([
        _point(
          index: 0,
          latitude: 37.1000,
          longitude: 127.1000,
          altitude: 100,
          timestamp: DateTime(2026, 4, 1, 8, 0, 0),
          speed: 1.2,
        ),
        _point(
          index: 1,
          latitude: 37.1002,
          longitude: 127.1002,
          altitude: 135,
          timestamp: DateTime(2026, 4, 1, 8, 0, 25),
          speed: 4.6,
        ),
        _point(
          index: 2,
          latitude: 37.1005,
          longitude: 127.1005,
          altitude: 175,
          timestamp: DateTime(2026, 4, 1, 8, 0, 50),
          speed: 5.0,
        ),
        _point(
          index: 3,
          latitude: 37.1008,
          longitude: 127.1009,
          altitude: 220,
          timestamp: DateTime(2026, 4, 1, 8, 1, 15),
          speed: 5.4,
        ),
        _point(
          index: 4,
          latitude: 37.1012,
          longitude: 127.1013,
          altitude: 228,
          timestamp: DateTime(2026, 4, 1, 8, 1, 40),
          speed: 4.8,
        ),
        _point(
          index: 5,
          latitude: 37.1017,
          longitude: 127.1019,
          altitude: 210,
          timestamp: DateTime(2026, 4, 1, 8, 2, 5),
          speed: 3.2,
        ),
      ]);

      expect(replay.thermalSegments, isNotEmpty);
      expect(replay.thermalSegments.first.label, '써멀 1');
      expect(replay.thermalSegments.first.altitudeGainMeters, greaterThan(30));
      expect(
        replay.thermalSegments.first.duration,
        greaterThan(const Duration(seconds: 20)),
      );
    });

    test('시간이 뒤섞인 포인트도 실제 시작과 종료 시각 기준으로 정렬한다', () {
      final replay = FlightReplayData.fromPoints([
        _point(
          index: 0,
          latitude: 37.2004,
          longitude: 127.2004,
          altitude: 210,
          timestamp: DateTime(2026, 4, 1, 9, 4, 0),
          speed: 5.1,
        ),
        _point(
          index: 1,
          latitude: 37.2000,
          longitude: 127.2000,
          altitude: 120,
          timestamp: DateTime(2026, 4, 1, 9, 0, 0),
          speed: 0.2,
        ),
        _point(
          index: 2,
          latitude: 37.2002,
          longitude: 127.2002,
          altitude: 165,
          timestamp: DateTime(2026, 4, 1, 9, 2, 0),
          speed: 4.2,
        ),
      ]);

      expect(replay.frames.first.timestamp, DateTime(2026, 4, 1, 9, 0, 0));
      expect(replay.frames.last.timestamp, DateTime(2026, 4, 1, 9, 4, 0));
      expect(replay.totalDuration, const Duration(minutes: 4));
      expect(replay.indexForElapsed(const Duration(minutes: 2)), 1);
    });

    test('마지막 GPS 지점에 가장 가까워도 남은 재생 시간은 보간한다', () {
      final start = DateTime(2026, 4, 1, 9);
      final replay = FlightReplayData.fromPoints([
        for (final seconds in [0, 80, 100])
          _point(
            index: seconds,
            latitude: 36.6,
            longitude: 128.1 + seconds / 10000,
            altitude: 400.0 - seconds,
            timestamp: start.add(Duration(seconds: seconds)),
          ),
      ]);

      expect(replay.indexForProgress(0.97), replay.frames.length - 1);
      final beforeEnd = replay.sampleFrameForProgress(0.97);
      expect(beforeEnd.elapsedDuration, const Duration(seconds: 97));
      expect(beforeEnd.longitude, lessThan(replay.frames.last.longitude));
      expect(replay.sampleFrameForProgress(1).elapsedDuration,
          const Duration(seconds: 100));
    });

    test('이륙을 기다린 시간은 3D 지도에서 이동한 거리로 표시하지 않는다', () {
      final start = DateTime(2026, 4, 1, 9);
      final replay = FlightReplayData.fromPoints([
        for (final i in [0, 1, 2])
          _point(
            index: i,
            latitude: 36.6,
            longitude: i == 2 ? 128.11 : 128.10,
            altitude: 400,
            timestamp: start.add(Duration(minutes: i * 5)),
          ),
      ]);

      expect(replay.distanceProgress(replay.sampleFrameForProgress(0.5)), 0);
      expect(replay.distanceProgress(replay.sampleFrameForProgress(0.75)),
          closeTo(0.5, 0.001));
      expect(replay.distanceProgress(replay.frames.last), 1);
    });

    test('경로 추적 중 선회해도 방향을 유지하고 선택 구간 양끝에서 시야를 넓힌다', () {
      final start = DateTime(2026, 4, 1, 9);
      final replay = FlightReplayData.fromPoints([
        for (final i in [0, 1, 2, 3, 4])
          _point(
            index: i,
            latitude: i == 2 ? 36.605 : 36.6,
            longitude: 128.1 + i * 0.001,
            altitude: 400,
            timestamp: start.add(Duration(seconds: i * 15)),
          ),
      ]);

      final views = [
        for (final t in [0.25, 0.5, 0.75])
          replay.trackingCamera(replay.sampleFrameForProgress(t),
              startIndex: 1, endIndex: 3),
      ];
      expect(views[0].bearing, views[1].bearing);
      expect(views[2].bearing, views[1].bearing);
      expect(views[1].zoom, greaterThan(views[0].zoom));
      expect(views[0].zoom, views[2].zoom);
      expect(views[1].latitude, greaterThan(views[0].latitude));
      expect(views[2].longitude, greaterThan(views[0].longitude));
    });

    test('지형 샘플 기준으로 전역 고도 편차를 보정한다', () {
      const terrainMeters = <double>[480, 575, 705, 500];
      const biasMeters = 35.0;
      // 이착륙 지점은 지면에 두고, 비행 중에는 지면에서 10m, 60m까지 오른다.
      const clearanceMeters = <double>[0, 10, 60, 0];
      double recordedAltitude(int index) =>
          terrainMeters[index] + biasMeters + clearanceMeters[index];

      final replay = FlightReplayData.fromPoints([
        _point(
          index: 0,
          latitude: 36.1000,
          longitude: 128.1000,
          altitude: recordedAltitude(0),
          timestamp: DateTime(2026, 4, 1, 11, 0, 0),
          speed: 0.3,
        ),
        _point(
          index: 1,
          latitude: 36.1004,
          longitude: 128.1004,
          altitude: recordedAltitude(1),
          timestamp: DateTime(2026, 4, 1, 11, 0, 40),
          speed: 5.2,
        ),
        _point(
          index: 2,
          latitude: 36.1008,
          longitude: 128.1008,
          altitude: recordedAltitude(2),
          timestamp: DateTime(2026, 4, 1, 11, 1, 20),
          speed: 6.1,
        ),
        _point(
          index: 3,
          latitude: 36.1012,
          longitude: 128.1011,
          altitude: recordedAltitude(3),
          timestamp: DateTime(2026, 4, 1, 11, 2, 0),
          speed: 1.8,
        ),
      ]);

      final alignment = FlightReplayTerrainAlignment.fromTerrainSamples(
        replay,
        terrainMeters,
      );

      expect(alignment.hasTerrainSamples, isTrue);
      expect(alignment.biasApplied, isTrue);
      expect(alignment.altitudeBiasMeters, closeTo(biasMeters, 5));
      expect(alignment.correctedClearanceAt(0), lessThan(35));
      expect(alignment.correctedClearanceAt(2), greaterThan(25));
      expect(alignment.correctedClearanceAt(3), lessThan(35));
    });

    test('지형 샘플이 일부 비어도 보간해서 정렬 데이터를 만든다', () {
      final replay = FlightReplayData.fromPoints([
        _point(
          index: 0,
          latitude: 37.3100,
          longitude: 127.4100,
          altitude: 410,
          timestamp: DateTime(2026, 4, 1, 12, 0, 0),
          speed: 0.2,
        ),
        _point(
          index: 1,
          latitude: 37.3103,
          longitude: 127.4104,
          altitude: 455,
          timestamp: DateTime(2026, 4, 1, 12, 0, 30),
          speed: 4.4,
        ),
        _point(
          index: 2,
          latitude: 37.3108,
          longitude: 127.4109,
          altitude: 520,
          timestamp: DateTime(2026, 4, 1, 12, 1, 0),
          speed: 5.3,
        ),
        _point(
          index: 3,
          latitude: 37.3112,
          longitude: 127.4115,
          altitude: 470,
          timestamp: DateTime(2026, 4, 1, 12, 1, 30),
          speed: 2.7,
        ),
      ]);

      final alignment = FlightReplayTerrainAlignment.fromTerrainSamples(
        replay,
        const [390, null, 450, null],
      );

      expect(alignment.frames, hasLength(replay.frames.length));
      expect(alignment.hasTerrainSamples, isTrue);
      expect(alignment.frameAt(1).isInterpolated, isTrue);
      expect(alignment.frameAt(1).terrainElevationMeters, greaterThan(390));
      expect(alignment.frameAt(1).terrainElevationMeters, lessThan(450));
      expect(alignment.visualClearanceAt(2), greaterThan(1));
    });
  });
}

FlightTrackPoint _point({
  required int index,
  required double latitude,
  required double longitude,
  required double altitude,
  required DateTime timestamp,
  double? speed,
}) {
  return FlightTrackPoint(
    id: 'point-$index',
    sessionId: 'session-1',
    timestamp: timestamp,
    latitude: latitude,
    longitude: longitude,
    altitude: altitude,
    speed: speed,
    heading: null,
    accuracy: 8,
  );
}
