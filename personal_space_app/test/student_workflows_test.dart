import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/backend_client.dart';
import 'package:personal_space_app/health_page.dart';
import 'package:personal_space_app/schedule_page.dart';

void main() {
  testWidgets('medicine quick log saves a taken record', (tester) async {
    final client = _StudentBackendClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HealthPage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add custom dose'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Medicine name'),
      'Vitamin D',
    );
    await tester.enterText(find.byType(TextField).first, '1 tablet');
    await tester.tap(find.text('Save medicine log'));
    await tester.pumpAndSettle();

    expect(client.lastCreatedResource, 'medicine');
    expect(client.lastCreated?['medicine_name'], 'Vitamin D');
    expect(client.lastCreated?['status'], 'taken');
  });

  testWidgets('health log rejects a non-numeric measurement', (tester) async {
    final client = _StudentBackendClient();
    final revision = ValueNotifier<int>(0);
    final selectedDate = ValueNotifier<DateTime>(DateTime.now());
    final detailsRequest = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    addTearDown(selectedDate.dispose);
    addTearDown(detailsRequest.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SchedulePage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
            selectedDate: selectedDate,
            detailsRequest: detailsRequest,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log Health'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Metric (e.g., Weight, Blood Pressure)'),
      'Sleep Duration',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Value (e.g., 75.5)'),
      'abc',
    );
    await tester.tap(find.text('Log Health'));
    await tester.pumpAndSettle();

    expect(find.text('Must be a number'), findsOneWidget);
    expect(client.lastCreatedResource, isNull);
  });

  testWidgets('schedule can save a study alarm', (tester) async {
    final client = _StudentBackendClient();
    final revision = ValueNotifier<int>(0);
    final selectedDate = ValueNotifier<DateTime>(DateTime.now());
    final detailsRequest = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    addTearDown(selectedDate.dispose);
    addTearDown(detailsRequest.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SchedulePage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
            selectedDate: selectedDate,
            detailsRequest: detailsRequest,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Study reminders'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Review circuits');
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();

    expect(client.lastCreatedResource, 'reminders');
    expect(client.lastCreated?['title'], 'Review circuits');
    expect(client.lastCreated?['category'], 'study');
  });
}

class _StudentBackendClient extends BackendClient {
  _StudentBackendClient()
    : super(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test');

  String? lastCreatedResource;
  Map<String, dynamic>? lastCreated;

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async => [];

  @override
  Future<Map<String, dynamic>> create(
    String resource,
    Map<String, dynamic> values,
  ) async {
    lastCreatedResource = resource;
    lastCreated = Map<String, dynamic>.from(values);
    return {'id': 'record-1', ...values};
  }
}
