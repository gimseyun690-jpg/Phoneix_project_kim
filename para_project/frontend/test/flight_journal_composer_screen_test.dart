import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paragliding_mvp_frontend/app.dart';
import 'package:paragliding_mvp_frontend/core/community_manager.dart';
import 'package:paragliding_mvp_frontend/core/flight_record_manager.dart';
import 'package:paragliding_mvp_frontend/models/app_models.dart';
import 'package:paragliding_mvp_frontend/repositories/mock_app_repository.dart';
import 'package:paragliding_mvp_frontend/screens/flight_journal_composer_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pilot = AppUser(
  id: 7,
  email: 'pilot@example.com',
  fullName: '테스트 파일럿',
  pilotLevel: PilotLevel.intermediate,
  isAdmin: false,
);
const _memo = '다음 연습 때 착륙 자세 확인';

void _seedFlight({int? siteId}) {
  final start = DateTime(2026, 4, 8, 12, 11);
  final end = start.add(const Duration(minutes: 8, seconds: 12));
  final session = FlightSession(
    id: 'demo',
    userId: _pilot.id,
    siteId: siteId,
    startedAt: start,
    endedAt: end,
    status: FlightSessionStatus.completed,
    durationSeconds: end.difference(start).inSeconds,
    totalDistanceMeters: 2300,
    minAltitudeMeters: 360,
    maxAltitudeMeters: 570,
    avgSpeedMps: 4.7,
    maxSpeedMps: 6,
    trackPointCount: 3,
    pausedDurationSeconds: 0,
    memo: _memo,
    createdAt: start,
    updatedAt: end,
  );
  FlightTrackPoint point(int index, DateTime time, double altitude) =>
      FlightTrackPoint(
        id: 'point-$index',
        sessionId: session.id,
        timestamp: time,
        latitude: 37 + index * 0.01,
        longitude: 127,
        altitude: altitude,
        speed: 5,
      );
  final points = [
    point(0, start, 500),
    point(1, start.add(const Duration(minutes: 3)), 570),
    point(2, end, 360),
  ];
  SharedPreferences.setMockInitialValues({
    'flight_sessions_v1': jsonEncode([session.toJson()]),
    'flight_track_points_v1_demo':
        jsonEncode(points.map((p) => p.toJson()).toList()),
  });
}

Future<CommunityManager> _openJournal(WidgetTester tester) async {
  final records = FlightRecordManager();
  final community = CommunityManager();
  addTearDown(records.dispose);
  addTearDown(community.dispose);
  await tester.pumpWidget(MaterialApp(
    key: UniqueKey(),
    routes: {AppRoutes.communityPostDetail: (_) => const SizedBox.shrink()},
    home: FlightJournalComposerScreen(
      repository: MockAppRepository(),
      user: _pilot,
      flightRecordManager: records,
      communityManager: community,
      sessionId: 'demo',
    ),
  ));
  await tester.pumpAndSettle();
  return community;
}

Finder _field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );

String _value(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

void main() {
  testWidgets('미지정 비행의 날짜와 수치를 한 번만 채우고 메모는 선택해서 가져온다', (tester) async {
    _seedFlight();
    final community = await _openJournal(tester);
    expect(_value(tester, '제목'), '4월 8일 비행일지');
    final draft = _value(tester, '비행 내용');
    for (final value in ['8분 12초', '2.3km', '12:14', '570m']) {
      expect(value.allMatches(draft), hasLength(1), reason: value);
    }
    expect(draft, isNot(contains(_memo)));
    expect(community.posts, isEmpty);

    final insert = find.text('현장 메모 가져오기');
    await tester.ensureVisible(insert);
    await tester.pumpAndSettle();
    await tester.tap(insert);
    await tester.pumpAndSettle();
    expect(_value(tester, '비행 내용'), '$draft\n\n$_memo');
    expect(find.text('현장 메모 추가됨'), findsOneWidget);

    await tester.tap(find.text('나만 보기로 저장하기'));
    await tester.pumpAndSettle();
    expect(community.posts.single.visibility, CommunityVisibility.private);
    expect(community.posts.single.body, '$draft\n\n$_memo');
  });

  testWidgets('저장한 일지를 다시 열어도 수정한 본문과 전체 공개 설정이 유지된다', (tester) async {
    _seedFlight(siteId: 1);
    await tester.binding.setSurfaceSize(const Size(500, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final community = await _openJournal(tester);
    const edited = '착륙 전에 바람 방향을 한 번 더 확인했다.';
    await tester.enterText(_field('비행 내용'), edited);
    await tester.tap(find.text('이륙장 커뮤니티에 공유'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('전체 공개'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('양평 패러밸리 피드에 게시하기'));
    await tester.pumpAndSettle();
    final saved = community.posts.single;
    expect(saved.weatherSummary, isEmpty);
    expect(saved.flyabilitySummary, isEmpty);
    expect(saved.visibility, CommunityVisibility.public);

    await _openJournal(tester);
    expect(_value(tester, '비행 내용'), edited);
    final chip = find.widgetWithText(ChoiceChip, '전체 공개');
    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    expect(find.text('양평 패러밸리 피드에 게시하기'), findsOneWidget);
  });
}
