import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rideshare_mobile/core/api_client.dart';
import 'package:rideshare_mobile/core/app_services.dart';
import 'package:rideshare_mobile/core/theme/app_theme.dart';
import 'package:rideshare_mobile/features/trips/trips.dart';

http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': data, 'meta': null}), 200);

Map<String, dynamic> _trip(String status) => {
      'id': 't1',
      'driverId': 'u1',
      'vehicleId': 'v1',
      'pricingMode': 'FIXED',
      'status': status,
      'departureAt': '2026-12-12T12:00:00.000Z',
      'seatsOffered': 3,
      'basePriceCents': 150000,
      'distanceKm': 115,
      'stops': [
        {'order': 0, 'name': 'Colombo Fort', 'lat': 6.93, 'lng': 79.84, 'distanceFromStartKm': 0},
        {'order': 1, 'name': 'Kandy', 'lat': 7.29, 'lng': 80.63, 'distanceFromStartKm': 115},
      ],
    };

/// Shows the screen as the Create trip tab, at the root of the app, and records each POST.
Future<List<(String, Map<String, dynamic>)>> _pump(WidgetTester tester, {String? vehicleId = 'v1'}) async {
  tester.view.physicalSize = const Size(390, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final posts = <(String, Map<String, dynamic>)>[];
  final client = MockClient((request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    if (request.method == 'POST') {
      posts.add((path, request.body.isEmpty ? {} : jsonDecode(request.body) as Map<String, dynamic>));
      return _ok({'trip': _trip(path.endsWith('/publish') ? 'SCHEDULED' : 'DRAFT')});
    }
    return _ok({'trip': _trip('SCHEDULED')});
  });
  final api = ApiClient(baseUrl: 'http://api.test/api/v1', tokenProvider: () async => 't', httpClient: client);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => AppServices(
      trips: TripRepository(api),
      driverVehicleId: vehicleId,
      vehicleSeatCapacity: 5,
      child: child!,
    ),
    home: const CreateTripScreen(),
  ));
  await tester.pumpAndSettle();
  return posts;
}

void main() {
  testWidgets('shows the whole form on one page, with no back button as a tab', (tester) async {
    await _pump(tester);

    expect(find.text('Create trip'), findsOneWidget);
    expect(find.text('FROM'), findsOneWidget);
    expect(find.text('TO'), findsOneWidget);
    expect(find.text('DATE'), findsOneWidget);
    expect(find.text('LEAVES AT'), findsOneWidget);
    expect(find.text('Seats to share'), findsOneWidget);
    expect(find.text('How passengers pay'), findsOneWidget);
    expect(find.text('Publish trip'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('asks for a price before saving', (tester) async {
    final posts = await _pump(tester);

    await tester.tap(find.text('Publish trip'));
    await tester.pump();

    expect(find.text('Enter an amount'), findsOneWidget);
    expect(posts, isEmpty);
  });

  testWidgets('Publish trip creates the trip, publishes it and opens it', (tester) async {
    final posts = await _pump(tester);

    await tester.enterText(find.widgetWithText(TextFormField, 'Price a seat, full route'), '1500');
    await tester.tap(find.text('Publish trip'));
    await tester.pumpAndSettle();

    expect(posts.map((p) => p.$1), ['/trips', '/trips/t1/publish']);
    expect(posts.first.$2['basePriceCents'], 150000);
    expect(posts.first.$2['seatsOffered'], 3);
    expect(posts.first.$2['vehicleId'], 'v1');
    expect(find.byType(DriverTripDetailScreen), findsOneWidget);
  });

  testWidgets('Auction asks for a starting bid instead', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Auction'));
    await tester.pump();
    expect(find.widgetWithText(TextFormField, 'Starting bid, full route'), findsOneWidget);
  });

  testWidgets('without an approved vehicle it points to My vehicles', (tester) async {
    await _pump(tester, vehicleId: null);
    expect(find.text('Add a vehicle and get it approved to start offering trips.'), findsOneWidget);
    expect(find.text('My vehicles'), findsOneWidget);
    expect(find.text('Publish trip'), findsNothing);
  });

  testWidgets('shows the date and the time apart, each on one line', (tester) async {
    await _pump(tester);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final date = find.textContaining(' ${tomorrow.day} ');
    expect(date, findsOneWidget);
    expect(tester.widget<Text>(date).data, isNot(contains('${tomorrow.year}')));
    expect(find.text('6:00 AM'), findsOneWidget);
    expect(tester.getSize(find.text('6:00 AM')).height, lessThan(30));
  });

  testWidgets('swaps from and to', (tester) async {
    await _pump(tester);
    expect(tester.getTopLeft(find.text('Colombo Fort')).dy, lessThan(tester.getTopLeft(find.text('Kandy')).dy));

    await tester.tap(find.byTooltip('Swap from and to'));
    await tester.pump();

    expect(tester.getTopLeft(find.text('Kandy')).dy, lessThan(tester.getTopLeft(find.text('Colombo Fort')).dy));
  });

  testWidgets('fits a 320 px wide screen, also with larger text', (tester) async {
    await _pump(tester);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
