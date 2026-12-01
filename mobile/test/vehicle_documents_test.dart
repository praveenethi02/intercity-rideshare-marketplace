import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rideshare_mobile/core/api_client.dart';
import 'package:rideshare_mobile/features/vehicle/screens/vehicle_documents_screen.dart';
import 'package:rideshare_mobile/features/vehicle/vehicle.dart';

http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': data, 'meta': null}), 200);

Map<String, dynamic> _doc(String type, String status, {String file = 'a.jpg'}) => {
      'id': 'd-$type',
      'docType': type,
      'fileUrl': 'http://files.test/$file?sig=1',
      'status': status,
      'uploadedAt': '2026-11-28T10:00:00Z',
    };

/// Records every upload and returns [docs] for the list.
class _Server {
  _Server(this.docs);
  final List<Map<String, dynamic>> docs;
  final List<http.Request> uploads = [];

  VehicleApi get api => VehicleApi(
        ApiClient(
          baseUrl: 'http://test/api/v1',
          tokenProvider: () async => 't',
          httpClient: MockClient((request) async {
            if (request.method == 'POST') {
              uploads.add(request);
              return _ok(_doc('REGISTRATION_CERT', 'UPLOADED'));
            }
            return _ok(docs);
          }),
        ),
      );
}

Future<void> _pump(
  WidgetTester tester,
  _Server server, {
  PickedVehicleFile? file,
  double width = 800,
  double height = 2000,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: VehicleDocumentsScreen(api: server.api, vehicleId: 'v1', pickFile: () async => file),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _cardOf(String label) => find.ancestor(of: find.text(label), matching: find.byType(Card)).first;

void main() {
  test('fileSizeLabel shows KB below 1 MB and MB above', () {
    expect(fileSizeLabel(3), '1 KB');
    expect(fileSizeLabel(850 * 1024), '850 KB');
    expect(fileSizeLabel((1.25 * 1024 * 1024).round()), '1.3 MB');
  });

  testWidgets('shows progress, sections, statuses and the rejected note', (tester) async {
    await _pump(tester, _Server([_doc('REGISTRATION_CERT', 'ACCEPTED'), _doc('INSURANCE', 'REJECTED')]));

    // The rejected insurance does not count.
    expect(find.text('1 of 4 required documents'), findsOneWidget);
    expect(find.text('Required'), findsOneWidget);
    expect(find.text('Optional photos'), findsOneWidget);
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('Not uploaded'), findsNWidgets(4));
    expect(find.text('Replace'), findsNWidgets(2));
    expect(find.textContaining('Uploaded Sat, 28 Nov 2026'), findsNWidgets(2));
    expect(find.textContaining('The admin rejected this file'), findsOneWidget);
  });

  testWidgets('says when every required document is in', (tester) async {
    await _pump(tester, _Server([for (final type in requiredVehicleDocTypes) _doc(type, 'UPLOADED')]));
    expect(find.text('4 of 4 required documents'), findsOneWidget);
    expect(find.textContaining('All required documents are in'), findsOneWidget);
  });

  testWidgets('shows a preview first and uploads only after Upload is tapped', (tester) async {
    final server = _Server([]);
    await _pump(tester, server, file: const PickedVehicleFile([1, 2, 3], 'cr-front.jpg'));
    final card = _cardOf('Registration certificate (CR)');

    await tester.tap(find.descendant(of: card, matching: find.text('Upload')));
    await tester.pumpAndSettle();
    expect(find.text('Upload Registration certificate (CR)?'), findsOneWidget);
    expect(find.text('cr-front.jpg'), findsOneWidget);
    expect(find.text('1 KB'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(server.uploads, isEmpty, reason: 'Cancel does not upload');

    await tester.tap(find.descendant(of: card, matching: find.text('Upload')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Upload').last);
    await tester.pumpAndSettle();

    expect(server.uploads, hasLength(1));
    expect(server.uploads.single.url.path, '/api/v1/vehicles/v1/documents');
    expect(find.text('Registration certificate (CR) uploaded'), findsOneWidget);
  });

  testWidgets('the preview shows a PDF icon for a PDF file', (tester) async {
    await _pump(tester, _Server([]), file: const PickedVehicleFile([1, 2, 3], 'insurance.pdf'));
    await tester.tap(find.descendant(of: _cardOf('Insurance certificate'), matching: find.text('Upload')));
    await tester.pumpAndSettle();
    expect(find.text('PDF document'), findsOneWidget);
  });

  testWidgets('a file over 5 MB is refused before the preview', (tester) async {
    final server = _Server([]);
    await _pump(tester, server, file: PickedVehicleFile(List.filled(5 * 1024 * 1024 + 1, 0), 'big.jpg'));
    await tester.tap(find.text('Upload').first);
    await tester.pumpAndSettle();

    expect(find.text('File is larger than 5 MB.'), findsOneWidget);
    expect(find.textContaining('Upload Registration'), findsNothing);
    expect(server.uploads, isEmpty);
  });

  testWidgets('tapping an uploaded photo opens it', (tester) async {
    await _pump(tester, _Server([_doc('PHOTO_FRONT', 'UPLOADED')]));
    await tester.tap(find.byTooltip('View photo'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('fits a 320 px wide screen', (tester) async {
    await _pump(
      tester,
      _Server([_doc('INSURANCE', 'REJECTED'), _doc('PHOTO_FRONT', 'ACCEPTED')]),
      width: 320,
      file: const PickedVehicleFile([1, 2, 3], 'a-very-long-file-name-from-the-phone-camera.jpg'),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Upload').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Upload Registration'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
