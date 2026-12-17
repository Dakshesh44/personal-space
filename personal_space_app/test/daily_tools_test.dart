import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/backend_client.dart';
import 'package:personal_space_app/expenses_page.dart';
import 'package:personal_space_app/shopping_page.dart';

void main() {
  testWidgets('expense form saves a valid entry', (tester) async {
    final client = _DailyToolsBackendClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExpensesPage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'What did you spend on?'),
      'Lunch',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), 'NaN');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    expect(client.lastCreated, isNull);

    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '180');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();

    expect(client.lastResource, 'expenses');
    expect(client.lastCreated?['title'], 'Lunch');
    expect(client.lastCreated?['amount'], 180.0);
    expect(client.lastCreated?['currency'], 'INR');
    expect(tester.takeException(), isNull);
  });

  testWidgets('shopping form saves an item and its quantity', (tester) async {
    final client = _DailyToolsBackendClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShoppingPage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Item'), 'Oats');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Quantity'),
      '2 packs',
    );
    await tester.tap(find.text('Save item'));
    await tester.pumpAndSettle();

    expect(client.lastResource, 'shopping_items');
    expect(client.lastCreated?['title'], 'Oats');
    expect(client.lastCreated?['quantity'], '2 packs');
    expect(client.lastCreated?['status'], 'needed');
    expect(tester.takeException(), isNull);
  });
}

class _DailyToolsBackendClient extends BackendClient {
  _DailyToolsBackendClient()
    : super(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test');

  String? lastResource;
  Map<String, dynamic>? lastCreated;

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async => [];

  @override
  Future<Map<String, dynamic>> create(
    String resource,
    Map<String, dynamic> values,
  ) async {
    lastResource = resource;
    lastCreated = Map<String, dynamic>.from(values);
    return {'id': 'record-1', ...values};
  }
}
