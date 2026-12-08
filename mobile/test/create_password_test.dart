import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rideshare_mobile/core/auth_service.dart';
import 'package:rideshare_mobile/core/theme/app_theme.dart';
import 'package:rideshare_mobile/features/auth/screens/create_password_screen.dart';

const _details = SignUpDetails(firstName: 'Nimal', lastName: 'Silva', phone: '+94771234567');

void main() {
  test('strength grows with each rule met and a long password', () {
    expect(passwordStrength(''), 0);
    expect(passwordStrength('abc'), 1);
    expect(passwordStrength('abcdefgh'), 2);
    expect(passwordStrength('abcdefg1'), 3);
    expect(passwordStrength('abcdefghijk1'), 4);
  });

  Future<Map<String, Map<String, dynamic>>> pump(WidgetTester tester, http.Response Function(String) answer) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String, Map<String, dynamic>>{};
    final client = MockClient((request) async {
      final path = request.url.path.replaceFirst('/api/v1', '');
      calls[path] = jsonDecode(request.body) as Map<String, dynamic>;
      return answer(path);
    });
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: CreatePasswordScreen(
        auth: AuthService('http://api.test/api/v1', httpClient: client),
        details: _details,
        onSignedIn: (_) {},
      ),
    ));
    return calls;
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  testWidgets('shows the strength and the rules as the user types', (tester) async {
    await pump(tester, (_) => http.Response('{}', 500));
    expect(find.bySemanticsLabel('Step 3 of 4'), findsOneWidget);

    await tester.enterText(field('Password'), 'abcdefg1');
    await tester.pump();
    expect(find.text('Good'), findsOneWidget);
    expect(find.bySemanticsLabel('A number, done'), findsOneWidget);

    await tester.enterText(field('Confirm password'), 'abcdefg1');
    await tester.pump();
    expect(find.text('Passwords match'), findsOneWidget);
  });

  testWidgets('Send OTP creates the account and opens the code step', (tester) async {
    final calls = await pump(
      tester,
      (_) => http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': {}, 'meta': {}}), 201),
    );
    await tester.enterText(field('Password'), 'Abcd1234');
    await tester.enterText(field('Confirm password'), 'Abcd1234');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(calls['/auth/register'], {
      'firstName': 'Nimal',
      'lastName': 'Silva',
      'phone': '+94771234567',
      'password': 'Abcd1234',
    });
    expect(find.text('Phone verification'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 4 of 4'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('the user from the API says whether they want to drive', () {
    final passenger = AppUser.fromJson({'id': 'u1', 'fullName': 'A B', 'phone': '', 'role': 'PASSENGER'});
    final picked = AppUser.fromJson(
      {'id': 'u1', 'fullName': 'A B', 'phone': '', 'role': 'PASSENGER', 'wantsToDrive': true},
    );
    expect(passenger.showsDriverSide, isFalse);
    expect(picked.showsDriverSide, isTrue);
    expect(passenger.copyWith(role: 'DRIVER').showsDriverSide, isTrue);
    expect(picked.copyWith(role: 'ADMIN').showsDriverSide, isFalse);
  });

  testWidgets('sends wantsToDrive when Driver was picked', (tester) async {
    final calls = <String, Map<String, dynamic>>{};
    final client = MockClient((request) async {
      calls[request.url.path.replaceFirst('/api/v1', '')] = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': {}, 'meta': {}}), 201);
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: CreatePasswordScreen(
        auth: AuthService('http://api.test/api/v1', httpClient: client),
        details: const SignUpDetails(firstName: 'Nimal', lastName: 'Silva', phone: '+94771234567', wantsToDrive: true),
        onSignedIn: (_) {},
      ),
    ));
    await tester.enterText(field('Password'), 'Abcd1234');
    await tester.enterText(field('Confirm password'), 'Abcd1234');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(calls['/auth/register']?['wantsToDrive'], isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('does not call the API when the passwords differ', (tester) async {
    final calls = await pump(tester, (_) => http.Response('{}', 500));
    await tester.enterText(field('Password'), 'Abcd1234');
    await tester.enterText(field('Confirm password'), 'Abcd12345');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    expect(find.text('The passwords do not match'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('fits a 320 x 568 screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: CreatePasswordScreen(auth: AuthService('http://api.test'), details: _details, onSignedIn: (_) {}),
    ));
    expect(tester.takeException(), isNull);
  });
}
