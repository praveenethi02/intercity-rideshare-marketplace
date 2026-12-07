import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rideshare_mobile/core/theme/app_theme.dart';
import 'package:rideshare_mobile/features/auth/screens/onboarding_screen.dart';

void main() {
  Future<List<String>> pump(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final finished = <String>[];
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: OnboardingScreen(onFinished: () => finished.add('done'))),
    );
    return finished;
  }

  testWidgets('Next shows each page, then finishes on the last one', (tester) async {
    final finished = await pump(tester);
    expect(find.text(onboardingPages.first.title), findsOneWidget);
    expect(find.bySemanticsLabel('Step 1 of 3'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text(onboardingPages[1].title), findsOneWidget);
    expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);
    expect(finished, isEmpty);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(finished, ['done']);
  });

  testWidgets('Skip finishes at once', (tester) async {
    final finished = await pump(tester);
    await tester.tap(find.text('Skip'));
    expect(finished, ['done']);
  });

  testWidgets('pages can be swiped', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text(onboardingPages[1].title), findsOneWidget);
  });

  testWidgets('fits a small 320 x 568 screen', (tester) async {
    await pump(tester, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
    expect(find.text('Next').hitTestable(), findsOneWidget);
  });
}
