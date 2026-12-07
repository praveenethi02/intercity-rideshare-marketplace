import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rideshare_mobile/core/theme/app_theme.dart';
import 'package:rideshare_mobile/features/auth/screens/choose_role_screen.dart';

void main() {
  Future<List<StartRole>> pump(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chosen = <StartRole>[];
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: ChooseRoleScreen(onChosen: chosen.add)));
    return chosen;
  }

  testWidgets('is step 1 of sign-up, starts on passenger and continues with it', (tester) async {
    final chosen = await pump(tester);
    expect(find.bySemanticsLabel('Step 1 of 4'), findsOneWidget);
    expect(find.text('Continue as passenger'), findsOneWidget);
    await tester.tap(find.text('Continue as passenger'));
    expect(chosen, [StartRole.passenger]);
  });

  testWidgets('picking driver changes the button and the result', (tester) async {
    final chosen = await pump(tester);
    await tester.tap(find.text('Driver'));
    await tester.pump();
    expect(find.text('Continue as driver'), findsOneWidget);
    await tester.tap(find.text('Continue as driver'));
    expect(chosen, [StartRole.driver]);
  });

  testWidgets('fits a 320 x 568 screen', (tester) async {
    await pump(tester, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
  });
}
