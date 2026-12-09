import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rideshare_mobile/core/api_client.dart';
import 'package:rideshare_mobile/core/app_services.dart';
import 'package:rideshare_mobile/core/auth_service.dart';
import 'package:rideshare_mobile/core/theme/app_theme.dart';
import 'package:rideshare_mobile/features/driver/driver.dart';
import 'package:rideshare_mobile/features/driver_mode/driver_account_screen.dart';
import 'package:rideshare_mobile/features/trips/trips.dart';

const _user = AppUser(id: 'u1', firstName: 'Kasun', fullName: 'Kasun Perera', phone: '+94771234567', role: 'DRIVER');

http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': data, 'meta': null}), 200);

Map<String, dynamic> _driver({String verification = 'APPROVED'}) => {
      'id': 'u1',
      'licenceNumber': 'B1234567',
      'licenceExpiry': '2099-01-31',
      'verification': verification,
      'accountStatus': 'ACTIVE',
      'averageRating': 4.8,
      'ratingCount': 12,
      'completedTrips': 32,
      'documents': const [],
    };

/// Shows the Account tab and records what was opened or pressed.
Future<List<String>> _pump(WidgetTester tester, {Map<String, dynamic>? driver}) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final events = <String>[];
  final client = MockClient((request) async {
    if (request.url.path.endsWith('/drivers/me')) {
      return driver == null
          ? http.Response(
              jsonEncode({
                'success': false,
                'message': 'Only drivers can do this',
                'data': null,
                'meta': {'code': 'FORBIDDEN'},
              }),
              403,
            )
          : _ok({'driver': driver});
    }
    return _ok({'routes': [], 'trips': []});
  });
  final api = ApiClient(baseUrl: 'http://api.test/api/v1', tokenProvider: () async => 't', httpClient: client);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => AppServices(trips: TripRepository(api), child: child!),
    routes: {'/vehicles': (_) => const Scaffold(body: Text('Vehicle list'))},
    home: DriverAccountScreen(
      user: _user,
      repository: DriverRepository(api),
      onSaveProfile: ({required firstName, required lastName, required email}) async {},
      onSignOut: () async => events.add('signed out'),
      onSwitchToPassenger: () => events.add('passenger'),
      onOpenRatings: () => events.add('ratings'),
    ),
  ));
  await tester.pumpAndSettle();
  return events;
}

void main() {
  testWidgets('shows the driver with their rating and the verified badge', (tester) async {
    await _pump(tester, driver: _driver());

    expect(find.text('Account'), findsWidgets);
    expect(find.text('Kasun Perera'), findsOneWidget);
    expect(find.text('Verified driver · ★ 4.8'), findsOneWidget);
    expect(find.text('32 completed trips'), findsOneWidget);
    expect(find.text('5 to upload'), findsOneWidget); // documents badge
    for (final link in ['My vehicles', 'Documents', 'Saved routes', 'Trip history', 'Ratings from passengers']) {
      expect(find.text(link), findsOneWidget);
    }
  });

  testWidgets('Switch changes to passenger mode', (tester) async {
    final events = await _pump(tester, driver: _driver());

    expect(find.text('You are in driver mode'), findsOneWidget);
    await tester.tap(find.text('Switch'));
    expect(events, ['passenger']);
  });

  testWidgets('My vehicles opens the vehicle list', (tester) async {
    await _pump(tester, driver: _driver());
    await tester.tap(find.text('My vehicles'));
    await tester.pumpAndSettle();
    expect(find.text('Vehicle list'), findsOneWidget);
  });

  testWidgets('someone not registered yet is offered to register, without documents', (tester) async {
    await _pump(tester);

    expect(find.text('Register as a driver'), findsOneWidget);
    expect(find.text('Documents'), findsNothing);
    expect(find.textContaining('Verified driver'), findsNothing);
  });

  testWidgets('a driver in review is shown as in review', (tester) async {
    await _pump(tester, driver: _driver(verification: 'PENDING'));
    expect(find.text('In review · ★ 4.8'), findsOneWidget);
  });

  testWidgets('Sign out asks first', (tester) async {
    final events = await _pump(tester, driver: _driver());
    await tester.ensureVisible(find.widgetWithText(ListTile, 'Sign out'));
    await tester.tap(find.widgetWithText(ListTile, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(events, ['signed out']);
  });

  testWidgets('the pencil opens Edit profile', (tester) async {
    await _pump(tester, driver: _driver());
    await tester.tap(find.byTooltip('Edit profile'));
    await tester.pumpAndSettle();
    expect(find.text('First name'), findsWidgets);
  });

  testWidgets('fits a 320 px wide screen', (tester) async {
    await _pump(tester, driver: _driver());
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
