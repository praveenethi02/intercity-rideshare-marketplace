import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rideshare_mobile/core/auth_service.dart';
import 'package:rideshare_mobile/core/widgets/common_widgets.dart';
import 'package:rideshare_mobile/features/auth/auth.dart';
import 'package:rideshare_mobile/features/auth/screens/verify_phone_screen.dart';
import 'package:rideshare_mobile/features/auth/widgets/auth_widgets.dart';

const _user = {'id': 'u1', 'fullName': 'Nimal Silva', 'phone': '+94771234567', 'role': 'PASSENGER'};
const _tokens = {'accessToken': 'access', 'refreshToken': 'refresh'};

http.Response _ok([Map<String, Object?>? data]) => http.Response(
      jsonEncode({'success': true, 'message': 'OK', 'data': data, 'meta': {}}),
      200,
    );

http.Response _fail(int status, String code, String message, [List<Map<String, String>>? details]) => http.Response(
      jsonEncode({
        'success': false,
        'message': message,
        'meta': {'code': code, if (details != null) 'details': details},
      }),
      status,
    );

/// Records each request as "path" and its JSON body, then answers with [handler].
class _Api {
  _Api(this.handler);
  final http.Response Function(String path) handler;
  final calls = <String, Map<String, dynamic>>{};

  late final client = MockClient((request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    calls[path] = jsonDecode(request.body) as Map<String, dynamic>;
    return handler(path);
  });
}

/// Pumps the login screen and returns the list that collects signed-in services.
Future<List<AuthService>> _pumpLogin(WidgetTester tester, _Api api) async {
  // Tall enough that every field is on screen.
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final signedIn = <AuthService>[];
  await tester.pumpWidget(MaterialApp(home: LoginScreen(onSignedIn: signedIn.add, httpClient: api.client)));
  return signedIn;
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

/// Types [code] on the on-screen number pad.
Future<void> _enterCode(WidgetTester tester, String code) async {
  for (final digit in code.split('')) {
    await tester.tap(find.descendant(of: find.byType(NumberPad), matching: find.text(digit)));
  }
  await tester.pump();
}

/// Removes the screen so the resend countdown stops before the test ends.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

void main() {
  test('fullPhoneNumber adds +94 to a local number', () {
    expect(fullPhoneNumber('077 123 4567'), '+94771234567');
    expect(fullPhoneNumber('771234567'), '+94771234567');
    expect(fullPhoneNumber('94771234567'), '+94771234567');
    expect(fullPhoneNumber('+94771234567'), '+94771234567');
  });

  group('validators', () {
    test('phone accepts the formats the backend accepts', () {
      for (final phone in ['0771234567', '94771234567', '+94771234567', '077 123-4567']) {
        expect(validatePhone(phone), isNull, reason: phone);
      }
      for (final phone in ['', '077123456', '0671234567', '+15551234567']) {
        expect(validatePhone(phone), isNotNull, reason: phone);
      }
    });

    test('new password needs 8 characters, a letter and a number', () {
      expect(validateNewPassword('Abcd1234'), isNull);
      expect(validateNewPassword('Abc123'), isNotNull);
      expect(validateNewPassword('abcdefgh'), isNotNull);
      expect(validateNewPassword('12345678'), isNotNull);
      expect(validateNewPassword('a1${'x' * 71}'), isNotNull);
    });

    test('code must be 6 digits', () {
      expect(validateOtp('123456'), isNull);
      expect(validateOtp('12345'), isNotNull);
      expect(validateOtp('12345a'), isNotNull);
    });
  });

  group('API address', () {
    test('uses API_BASE_URL when the build gives one', () {
      expect(defaultApiBaseUrl(fromEnvironment: 'http://server.lk:4000/api/v1'), 'http://server.lk:4000/api/v1');
      expect(defaultApiBaseUrl(fromEnvironment: 'http://server.lk:4000/api/v1', isWeb: true),
          'http://server.lk:4000/api/v1');
    });

    test("keeps today's defaults when API_BASE_URL is empty", () {
      expect(defaultApiBaseUrl(fromEnvironment: '', isWeb: false), 'http://10.0.2.2:4000/api/v1');
      expect(defaultApiBaseUrl(fromEnvironment: '', isWeb: true), 'http://localhost:4000/api/v1');
    });

    testWidgets('signing in calls the API at API_BASE_URL', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Uri? called;
      final client = MockClient((request) async {
        called = request.url;
        return _ok({'user': _user, 'tokens': _tokens});
      });
      await tester.pumpWidget(MaterialApp(
        home: LoginScreen(
          onSignedIn: (_) {},
          httpClient: client,
          defaultBaseUrl: defaultApiBaseUrl(fromEnvironment: 'http://server.lk:4000/api/v1'),
        ),
      ));

      await tester.enterText(_field('Mobile number'), '0771234567');
      await tester.enterText(_field('Password'), 'Abcd1234');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(called.toString(), 'http://server.lk:4000/api/v1/auth/login');
    });

    testWidgets('Developer settings show in debug builds and hide in release builds', (tester) async {
      await _pumpLogin(tester, _Api((_) => _ok()));
      expect(find.text('Developer settings'), findsOneWidget);

      await tester.pumpWidget(MaterialApp(home: LoginScreen(onSignedIn: (_) {}, showDeveloperSettings: false)));
      expect(find.text('Developer settings'), findsNothing);
      expect(find.text('Sign up'), findsOneWidget);
    });
  });

  group('sign in', () {
    testWidgets('shows the logo above the title', (tester) async {
      await _pumpLogin(tester, _Api((_) => _ok()));

      expect(find.bySemanticsLabel('Ride Share'), findsOneWidget);
      expect(tester.getSize(find.byType(AppLogo)).width, 168);
      expect(tester.getBottomLeft(find.byType(AppLogo)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.text('Login to Your Account')).dy));
    });

    testWidgets('fits a 320 px wide screen and scrolls with the keyboard open', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.reset);
      await tester
          .pumpWidget(MaterialApp(home: LoginScreen(onSignedIn: (_) {}, httpClient: _Api((_) => _ok()).client)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(AppLogo), findsOneWidget);

      // The list builds its rows lazily, so scroll until the button exists, then bring it fully on screen.
      await tester.scrollUntilVisible(find.text('Sign up'), 100, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Sign up'));
      await tester.pumpAndSettle();
      expect(find.text('Sign up').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('signs in and sends the entered details', (tester) async {
      final api = _Api((_) => _ok({'user': _user, 'tokens': _tokens}));
      final signedIn = await _pumpLogin(tester, api);

      await tester.enterText(_field('Mobile number'), '0771234567');
      await tester.enterText(_field('Password'), 'Abcd1234');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(api.calls['/auth/login'], {'phone': '+94771234567', 'password': 'Abcd1234'});
      expect(signedIn.single.user?.fullName, 'Nimal Silva');
    });

    testWidgets('shows the server message for a wrong password', (tester) async {
      final api = _Api((_) => _fail(401, 'INVALID_CREDENTIALS', 'Incorrect phone number or password'));
      final signedIn = await _pumpLogin(tester, api);

      await tester.enterText(_field('Mobile number'), '0771234567');
      await tester.enterText(_field('Password'), 'wrong');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Incorrect phone number or password'), findsOneWidget);
      expect(signedIn, isEmpty);
    });

    testWidgets('the Facebook and website buttons say they are coming soon', (tester) async {
      await _pumpLogin(tester, _Api((_) => _ok()));
      await tester.tap(find.bySemanticsLabel('Our Facebook page'));
      await tester.pump();
      expect(find.text('Our Facebook page is coming soon.'), findsOneWidget);
    });

    testWidgets('does not call the API when the form is invalid', (tester) async {
      final api = _Api((_) => _ok());
      await _pumpLogin(tester, api);

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pump();

      expect(find.textContaining('valid mobile number'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('an unverified account is sent a code and asked for it', (tester) async {
      final api = _Api((path) => switch (path) {
            '/auth/login' => _fail(403, 'PHONE_NOT_VERIFIED', 'Verify your phone number first'),
            _ => _ok(),
          });
      await _pumpLogin(tester, api);

      await tester.enterText(_field('Mobile number'), '0771234567');
      await tester.enterText(_field('Password'), 'Abcd1234');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(api.calls['/auth/otp/resend'], {'phone': '+94771234567'});
      expect(find.text('Phone verification'), findsOneWidget);
      await _finish(tester);
    });
  });

  group('registration', () {
    /// Opens sign-up, picks passenger and fills step 2, the details.
    Future<void> openAndFillDetails(WidgetTester tester, {String lastName = 'Silva'}) async {
      await tester.tap(find.widgetWithText(TextButton, 'Sign up'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue as passenger'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('First name'), 'Nimal');
      await tester.enterText(_field('Last name'), lastName);
      await tester.enterText(_field('Mobile number'), '0771234567');
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
    }

    /// Fills both steps, leaving the user on the password step.
    Future<void> openAndFill(WidgetTester tester) async {
      await openAndFillDetails(tester);
      await tester.enterText(_field('Password'), 'Abcd1234');
      await tester.enterText(_field('Confirm password'), 'Abcd1234');
    }

    testWidgets('registers, verifies the code and signs in', (tester) async {
      final api =
          _Api((path) => path == '/auth/otp/verify' ? _ok({'user': _user, 'tokens': _tokens}) : _ok({'user': _user}));
      final signedIn = await _pumpLogin(tester, api);

      await openAndFill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Send OTP'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // The optional email is left out, as the backend rejects an empty one.
      expect(api.calls['/auth/register'], {
        'firstName': 'Nimal',
        'lastName': 'Silva',
        'phone': '+94771234567',
        'password': 'Abcd1234',
      });
      expect(find.text('Phone verification'), findsOneWidget);
      expect(find.textContaining('Send a new code in'), findsOneWidget);

      await _enterCode(tester, '123456');
      await tester.tap(find.widgetWithText(FilledButton, 'Verify code'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(api.calls['/auth/otp/verify'], {'phone': '+94771234567', 'otp': '123456'});
      expect(signedIn.single.user?.id, 'u1');
      await _finish(tester);
    });

    testWidgets('rejects passwords that do not match', (tester) async {
      final api = _Api((_) => _ok());
      await _pumpLogin(tester, api);

      await openAndFill(tester);
      await tester.enterText(_field('Confirm password'), 'Different1');
      await tester.tap(find.widgetWithText(FilledButton, 'Send OTP'));
      await tester.pump();

      expect(find.text('The passwords do not match'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('asks for both the first and the last name', (tester) async {
      final api = _Api((_) => _ok());
      await _pumpLogin(tester, api);

      await openAndFillDetails(tester, lastName: '  ');

      expect(find.text('Enter your last name'), findsOneWidget);
      expect(find.text('Create a strong password'), findsNothing);
      expect(api.calls, isEmpty);
    });

    testWidgets('sign-up starts with the role, then step 2 checks the number and the email', (tester) async {
      await _pumpLogin(tester, _Api((_) => _ok()));
      await tester.tap(find.widgetWithText(TextButton, 'Sign up'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Step 1 of 4'), findsOneWidget);
      expect(find.text('How will you travel?'), findsOneWidget);
      await tester.tap(find.text('Continue as passenger'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Step 2 of 4'), findsOneWidget);
      await tester.enterText(_field('Mobile number'), '12345');
      await tester.enterText(_field('Email (optional)'), 'not-an-email');
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pump();

      expect(find.textContaining('valid mobile number'), findsOneWidget);
      expect(find.text('Enter a valid email address'), findsOneWidget);
    });

    testWidgets('shows when the phone is already registered', (tester) async {
      final api = _Api((_) => _fail(409, 'PHONE_ALREADY_REGISTERED', 'This phone number is already registered'));
      await _pumpLogin(tester, api);

      await openAndFill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Send OTP'));
      await tester.pumpAndSettle();

      expect(find.text('This phone number is already registered'), findsOneWidget);
      expect(find.text('Phone verification'), findsNothing);
    });

    testWidgets('shows validation messages from the server', (tester) async {
      final api = _Api((_) => _fail(400, 'VALIDATION_ERROR', 'Validation failed', [
            {'field': 'phone', 'message': 'Enter a valid Sri Lankan mobile number'},
          ]));
      await _pumpLogin(tester, api);

      await openAndFill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Send OTP'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid Sri Lankan mobile number'), findsOneWidget);
    });

    testWidgets('a wrong code keeps the user on the code screen', (tester) async {
      final api = _Api((path) => path == '/auth/otp/verify'
          ? _fail(400, 'OTP_INVALID_OR_EXPIRED', 'The code is incorrect or has expired')
          : _ok({'user': _user}));
      final signedIn = await _pumpLogin(tester, api);

      await openAndFill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Send OTP'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await _enterCode(tester, '000000');
      await tester.tap(find.widgetWithText(FilledButton, 'Verify code'));
      await tester.pump();
      await tester.pump();

      expect(find.text('The code is incorrect or has expired'), findsOneWidget);
      expect(signedIn, isEmpty);
      await _finish(tester);
    });

    testWidgets('a new code can be requested after the countdown', (tester) async {
      final api = _Api((_) => _ok({'user': _user}));
      await _pumpLogin(tester, api);

      await openAndFill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Send OTP'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.textContaining('Send a new code in'), warnIfMissed: false);
      await tester.pump();
      expect(api.calls.containsKey('/auth/otp/resend'), isFalse);

      await tester.pump(const Duration(seconds: 60));
      await tester.tap(find.text('Send a new code'));
      await tester.pump();
      await tester.pump();

      expect(api.calls['/auth/otp/resend'], {'phone': '+94771234567'});
      expect(find.text('Send a new code in 60s'), findsOneWidget);
      await _finish(tester);
    });
  });

  group('forgotten password', () {
    testWidgets('sends a code, resets the password and returns to sign in', (tester) async {
      final api = _Api((_) => _ok());
      await _pumpLogin(tester, api);

      await tester.enterText(_field('Mobile number'), '0771234567');
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      // The number already entered is carried over.
      await tester.tap(find.widgetWithText(FilledButton, 'Send code'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(api.calls['/auth/password/forgot'], {'phone': '+94771234567'});

      await tester.enterText(_field('Code'), '123456');
      await tester.enterText(_field('New password'), 'Newpass123');
      await tester.enterText(_field('Confirm new password'), 'Newpass123');
      await tester.tap(find.widgetWithText(FilledButton, 'Change password'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(
          api.calls['/auth/password/reset'], {'phone': '+94771234567', 'otp': '123456', 'newPassword': 'Newpass123'});
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.textContaining('Password changed'), findsOneWidget);
    });
  });

  group('code step', () {
    Future<_Api> pumpCode(WidgetTester tester, {int? step}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api((_) => _fail(400, 'OTP_INVALID_OR_EXPIRED', 'The code is incorrect or has expired'));
      await tester.pumpWidget(MaterialApp(
        home: VerifyPhoneScreen(
          auth: AuthService('http://api.test/api/v1', httpClient: api.client),
          phone: '+94771234567',
          onSignedIn: (_) {},
          step: step,
        ),
      ));
      return api;
    }

    testWidgets('the pad types digits, deletes and stops at six', (tester) async {
      await pumpCode(tester, step: 4);
      expect(find.bySemanticsLabel('Step 4 of 4'), findsOneWidget);
      await _enterCode(tester, '1234567');
      expect(find.bySemanticsLabel('Code, 6 of 6 digits entered'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Delete'));
      await tester.pump();
      expect(find.bySemanticsLabel('Code, 5 of 6 digits entered'), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('asks for all six digits before calling the API', (tester) async {
      final api = await pumpCode(tester);
      expect(find.textContaining('Step'), findsNothing);
      await _enterCode(tester, '123');
      await tester.tap(find.widgetWithText(FilledButton, 'Verify code'));
      await tester.pump();
      expect(find.text('Enter the 6-digit code'), findsOneWidget);
      expect(api.calls, isEmpty);
      await _finish(tester);
    });

    testWidgets('fits a 320 x 568 screen', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: VerifyPhoneScreen(
          auth: AuthService('http://api.test/api/v1', httpClient: _Api((_) => _ok()).client),
          phone: '+94771234567',
          onSignedIn: (_) {},
          step: 3,
        ),
      ));
      expect(tester.takeException(), isNull);
      await _finish(tester);
    });
  });
}
