import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:paragliding_mvp_frontend/app.dart';

void main() {
  testWidgets('login button stays reachable on short screens', (tester) async {
    tester.view.physicalSize = const Size(360, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ParaglidingApp());
    final login = find.text('로그인');
    await tester.ensureVisible(login);
    await tester.pumpAndSettle();

    expect(login.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login screen renders', (tester) async {
    await tester.pumpWidget(const ParaglidingApp());

    expect(find.text('패러글라이딩 브리핑'), findsOneWidget);
    expect(find.text('로그인'), findsOneWidget);
  });
}
