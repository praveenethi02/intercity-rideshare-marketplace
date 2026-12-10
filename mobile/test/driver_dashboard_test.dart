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
import 'package:rideshare_mobile/features/driver_mode/driver_dashboard_screen.dart';
import 'package:rideshare_mobile/features/trips/trips.dart';

const _user = AppUser(id: 'u1', firstName: 'Kasun', fullName: 'Kasun Perera', phone: '+94771234567', role: 'DRIVER');

http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': data, 'meta': null}), 200);

http.Response _forbidden() => http.Response(
      jsonEncode({
        'success': false,
        'message': 'Only drivers can do this',
        'data': null,
        'meta': {'code': 'FORBIDDEN'}
      }),
      403,
    );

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

Map<String, dynamic> _trip(String id, String departure, {String to = 'Kandy', int reserved = 0}) => {
      'id': id,
      'driverId': 'u1',
      'vehicleId': 'v1',
      'pricingMode': 'FIXED',
      'status': 'SCHEDULED',
      'departureAt': departure,
      'seatsOffered': 4,
      'basePriceCents': 150000,
      'distanceKm': 115,
      'stops': [
        {'order': 0, 'name': 'Colombo Fort', 'lat': 6.93, 'lng': 79.84, 'distanceFromStartKm': 0},
        {'order': 1, 'name': to, 'lat': 7.29, 'lng': 80.63, 'distanceFromStartKm': 115},
      ],
      'legs': [
        {'legIndex': 0, 'seatsReserved': reserved, 'seatsAvailable': 4 - reserved},
      ],
    };

/// Answers the driver API calls and records the paths asked for.
Future<List<Uri>> _pump(
  WidgetTester tester, {
  Object? driver,
  List<Map<String, dynamic>> trips = const [],
  String? vehicleId = 'v1',
  List<String>? opened,
  Future<String?> Function()? checkVehicle,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final asked = <Uri>[];
  final client = MockClient((request) async {
    asked.add(request.url);
    final path = request.url.path.replaceFirst('/api/v1', '');
    if (request.method == 'POST') return _ok({'trip': trips.first});
    return switch (path) {
      '/drivers/me' => driver == null ? _forbidden() : _ok({'driver': driver}),
      '/drivers/me/earnings' => _ok({
          'earnings': {
            'currency': 'LKR',
            'seatEarnings': 1840000,
            'cargoEarnings': 0,
            'platformFees': 0,
            'paidOut': 0,
            'pendingPayout': 0,
            'completedTrips': 6,
            'monthly': const [],
          },
        }),
      '/trips/mine' => _ok({'trips': trips}),
      _ => _ok({}),
    };
  });
  final api = ApiClient(baseUrl: 'http://api.test/api/v1', tokenProvider: () async => 't', httpClient: client);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => AppServices(
      trips: TripRepository(api),
      driverVehicleId: vehicleId,
      checkDriverVehicle: checkVehicle,
      child: child!,
    ),
    home: DriverDashboardScreen(
      user: _user,
      repository: DriverRepository(api),
      clock: () => DateTime(2026, 12, 9, 9),
      onOpenEarnings: () => opened?.add('earnings'),
      onOpenAccount: () => opened?.add('account'),
    ),
  ));
  await tester.pumpAndSettle();
  return asked;
}

void main() {
  testWidgets('greets the driver and shows the last 7 days of earnings', (tester) async {
    final opened = <String>[];
    final asked = await _pump(tester, driver: _driver(), opened: opened);

    expect(find.text('Good morning, Kasun'), findsOneWidget);
    expect(find.text('Earned in the last 7 days'), findsOneWidget);
    expect(find.textContaining('18,400'), findsOneWidget);
    expect(find.text('6 trips completed'), findsOneWidget);
    final earnings = asked.firstWhere((u) => u.path.endsWith('/drivers/me/earnings'));
    expect(earnings.queryParameters, {'from': '2026-12-03', 'to': '2026-12-09'});

    await tester.tap(find.text('Earned in the last 7 days'));
    expect(opened, ['earnings']);
  });

  testWidgets('shows the next trip first and the ones after it under Upcoming', (tester) async {
    await _pump(tester, driver: _driver(), trips: [
      _trip('t2', '2026-12-12T12:00:00.000Z', to: 'Galle'),
      _trip('t1', '2026-12-10T07:30:00.000Z', reserved: 3),
      _trip('t3', '2026-12-13T02:00:00.000Z', to: 'Jaffna'),
    ]);

    expect(find.textContaining('Next trip'), findsOneWidget);
    expect(find.text('Colombo Fort → Kandy'), findsOneWidget);
    expect(find.textContaining('3 of 4'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Colombo Fort → Galle'), findsOneWidget);
    expect(find.text('Colombo Fort → Jaffna'), findsOneWidget);
  });

  testWidgets('with no trips it points to the Create trip tab, without its own button', (tester) async {
    await _pump(tester, driver: _driver());

    expect(find.text('No trips coming up'), findsOneWidget);
    expect(find.textContaining('from the Create trip tab'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Create trip'), findsNothing);
  });

  testWidgets('shows a banner of tips under the earnings', (tester) async {
    await _pump(tester, driver: _driver());
    expect(find.text('Drive more, earn more'), findsOneWidget);
    await tester.drag(find.text('Drive more, earn more'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Post early, fill every seat'), findsOneWidget);
  });

  testWidgets('the next trip has Passengers and Start trip, and Start trip asks first', (tester) async {
    final asked = await _pump(tester, driver: _driver(), trips: [_trip('t1', '2026-12-09T07:30:00.000Z', reserved: 3)]);

    expect(find.textContaining('Next trip · Today'), findsOneWidget);
    expect(find.textContaining('LKR 4,500'), findsOneWidget); // 3 booked seats
    expect(find.text('Passengers'), findsOneWidget);

    await tester.tap(find.text('Start trip'));
    await tester.pumpAndSettle();
    expect(find.text('Start this trip?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Start trip').last);
    await tester.pump();
    expect(asked.where((u) => u.path.endsWith('/trips/t1/start')), hasLength(1));
  });

  testWidgets('a driver whose vehicle is added but still in review is not asked to add one', (tester) async {
    await _pump(
      tester,
      driver: _driver(),
      vehicleId: null,
      checkVehicle: () async =>
          'Your vehicle is waiting for admin approval. You can create a trip once it is approved.',
    );
    expect(find.text('Add a vehicle and get it approved to start offering trips.'), findsNothing);
  });

  testWidgets('a new driver sees two notices, the join picture and the usual home', (tester) async {
    final asked = await _pump(tester);

    expect(find.text('Verify your driver details'), findsOneWidget);
    expect(find.text('Enter your document details'), findsOneWidget);
    expect(find.text('Become a driver'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Join RideShare')), findsOneWidget);
    expect(find.text('Earned in the last 7 days'), findsOneWidget);
    expect(find.text('No trips coming up'), findsOneWidget);
    expect(asked.where((u) => u.path.endsWith('/earnings')), isEmpty);

    await tester.tap(find.text('Verify your driver details'));
    await tester.pumpAndSettle();
    expect(find.text('Become a driver'), findsWidgets); // the details form
  });

  testWidgets('an approved driver does not see the join picture', (tester) async {
    await _pump(tester, driver: _driver());
    expect(find.bySemanticsLabel(RegExp('Join RideShare')), findsNothing);
  });

  testWidgets('a driver still in review is told what is left', (tester) async {
    await _pump(tester, driver: _driver(verification: 'PENDING'));
    expect(find.text('Enter your document details'), findsOneWidget);
    expect(find.text('Upload 5 more documents to finish your application.'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Join RideShare')), findsOneWidget);
  });

  testWidgets('an approved driver without a vehicle is asked to add one', (tester) async {
    await _pump(tester, driver: _driver(), vehicleId: null);
    expect(find.text('Add a vehicle and get it approved to start offering trips.'), findsOneWidget);
  });

  testWidgets('the bell opens Notifications', (tester) async {
    await _pump(tester, driver: _driver());
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No notifications yet'), findsOneWidget);
  });

  testWidgets('fits a 320 px wide screen', (tester) async {
    await _pump(tester, driver: _driver(), trips: [_trip('t1', '2026-12-10T07:30:00.000Z')]);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
