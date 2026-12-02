import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rideshare_mobile/core/api_client.dart';
import 'package:rideshare_mobile/features/vehicle/screens/vehicle_verification_screen.dart';
import 'package:rideshare_mobile/features/vehicle/vehicle.dart';
import 'package:rideshare_mobile/features/vehicle/widgets/vehicle_widgets.dart';

http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': data, 'meta': null}), 200);

VerificationInfo _info(String status, {List<String> missing = const [], String? reason}) =>
    VerificationInfo(status: status, missingDocuments: missing, rejectionReason: reason);

List<ProgressStepState> _states(VerificationInfo v) => [for (final s in verificationSteps(v)) s.state];

Future<void> _pump(WidgetTester tester, VerificationInfo info, {double width = 800}) async {
  tester.view.physicalSize = Size(width, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = VehicleApi(ApiClient(
    baseUrl: 'http://test/api/v1',
    tokenProvider: () async => 't',
    httpClient: MockClient((_) async => _ok({
          'status': info.status,
          'missingDocuments': info.missingDocuments,
          'rejectionReason': info.rejectionReason,
        })),
  ));
  await tester.pumpWidget(MaterialApp(
    home: VehicleVerificationScreen(api: api, vehicleId: 'v1'),
    onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Documents screen'))),
  ));
  await tester.pumpAndSettle();
}

const _done = ProgressStepState.done;
const _current = ProgressStepState.current;
const _waiting = ProgressStepState.waiting;

void main() {
  group('verificationSteps', () {
    test('documents missing: upload is the current step', () {
      expect(_states(_info('NOT_SUBMITTED', missing: ['INSURANCE'])), [_current, _waiting, _waiting]);
      expect(verificationSteps(_info('NOT_SUBMITTED', missing: ['INSURANCE'])).first.subtitle, '1 still missing');
    });

    test('documents ready: sending is the current step', () {
      expect(_states(_info('NOT_SUBMITTED')), [_done, _current, _waiting]);
    });

    test('pending, approved and rejected', () {
      expect(_states(_info('PENDING')), [_done, _done, _current]);
      expect(_states(_info('APPROVED')), [_done, _done, _done]);
      expect(_states(_info('REJECTED')), [_done, _current, ProgressStepState.failed]);
      expect(_states(_info('REJECTED', missing: ['PHOTO_FRONT'])), [_current, _waiting, ProgressStepState.failed]);
    });
  });

  testWidgets('missing documents are listed and Submit waits for them', (tester) async {
    await _pump(tester, _info('NOT_SUBMITTED', missing: ['INSURANCE', 'PHOTO_FRONT']));

    expect(find.text('Not submitted yet'), findsOneWidget);
    expect(find.text('Insurance certificate'), findsOneWidget);
    expect(find.text('Photo – front (plate visible)'), findsOneWidget);
    expect(find.text('Upload the missing documents first.'), findsOneWidget);
    final submit = tester.widget<ButtonStyleButton>(
      find.ancestor(
          of: find.text('Submit for review'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
    );
    expect(submit.onPressed, isNull);

    await tester.tap(find.text('Upload documents'));
    await tester.pumpAndSettle();
    expect(find.text('Documents screen'), findsOneWidget);
  });

  testWidgets('a rejected vehicle shows the admin reason and can be sent again', (tester) async {
    await _pump(tester, _info('REJECTED', reason: 'The plate photo is blurry'));

    expect(find.text('Not approved'), findsOneWidget);
    expect(find.text('Reason from admin: The plate photo is blurry'), findsOneWidget);
    expect(find.text('Missing documents'), findsNothing);
    final submit = tester.widget<ButtonStyleButton>(
      find.ancestor(
          of: find.text('Submit for review'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
    );
    expect(submit.onPressed, isNotNull);
  });

  testWidgets('an approved vehicle has no Submit button', (tester) async {
    await _pump(tester, _info('APPROVED'));
    expect(find.text('Vehicle approved'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Submit for review'), findsNothing);
  });

  testWidgets('fits a 320 px wide screen', (tester) async {
    await _pump(tester, _info('REJECTED', missing: ['REGISTRATION_CERT'], reason: 'The registration copy is cut off'),
        width: 320);
    expect(find.text('Not approved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
