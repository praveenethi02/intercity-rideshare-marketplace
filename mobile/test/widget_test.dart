// Smoke test. Also stops `flutter create .` from adding its default counter test.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rideshare_mobile/core/session_store.dart';
import 'package:rideshare_mobile/main.dart';

void main() {
  testWidgets('app starts on the sign-in screen', (tester) async {
    await tester.pumpWidget(RideshareApp(store: MemorySessionStore(baseUrl: 'http://localhost:4000/api/v1')));
    await tester.pumpAndSettle();
    expect(find.text('Mobile number'), findsWidgets);
    expect(find.text('Password'), findsWidgets);
  });

  testWidgets('sign-in has no manual vehicle settings', (tester) async {
    await tester.pumpWidget(RideshareApp(store: MemorySessionStore(baseUrl: 'http://localhost:4000/api/v1')));
    await tester.pumpAndSettle();
    // The logo sits above the form, so scroll down to the settings first.
    await tester.scrollUntilVisible(find.text('Developer settings'), 100, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Developer settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Developer settings'));
    await tester.pumpAndSettle();
    expect(find.text('API base URL'), findsOneWidget);
    expect(find.textContaining('Vehicle ID'), findsNothing);
    expect(find.textContaining('Vehicle seats'), findsNothing);
    expect(find.text('00000000-0000-4000-8000-000000000001'), findsNothing);
  });
}
