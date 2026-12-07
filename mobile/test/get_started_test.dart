import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rideshare_mobile/core/theme/app_theme.dart';
import 'package:rideshare_mobile/features/auth/screens/get_started_screen.dart';

void main() {
  Future<List<String>> pump(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final events = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: GetStartedScreen(onGetStarted: () => events.add('start'), onSignIn: () => events.add('sign in')),
    ));
    return events;
  }

  testWidgets('sliding the knob all the way starts sign-up', (tester) async {
    final events = await pump(tester);
    await tester.drag(find.byIcon(Icons.arrow_forward), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(events, ['start']);
  });

  testWidgets('a short slide springs back and does nothing', (tester) async {
    final events = await pump(tester);
    await tester.drag(find.byIcon(Icons.arrow_forward), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(events, isEmpty);
  });

  testWidgets('tapping the control also starts, for people who cannot drag', (tester) async {
    final events = await pump(tester);
    await tester.tap(find.text('Slide to get started'));
    await tester.pumpAndSettle();
    expect(events, ['start']);
    expect(find.bySemanticsLabel('Slide to get started'), findsOneWidget);
  });

  testWidgets('Sign in opens sign in', (tester) async {
    final events = await pump(tester);
    await tester.tap(find.text('Sign in'));
    expect(events, ['sign in']);
  });

  testWidgets('fits a small 320 x 568 screen', (tester) async {
    await pump(tester, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
  });
}
