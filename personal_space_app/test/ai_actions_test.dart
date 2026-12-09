import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/assistant_page.dart';
import 'package:personal_space_app/backend_client.dart';

void main() {
  testWidgets('assistant requires confirmation before applying a task update', (
    tester,
  ) async {
    final client = _FakeAssistantClient();
    var dataChanges = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AssistantPage(
            client: client,
            onDataChanged: () => dataChanges++,
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextField),
      'Mark Write release notes completed',
    );
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Review AI changes'), findsOneWidget);
    expect(client.appliedItems, isEmpty);
    await tester.tap(find.text('Apply changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(client.appliedItems, hasLength(1));
    expect(client.appliedItems.single['operation'], 'update');
    expect(dataChanges, 1);
    expect(find.textContaining('recorded 1 action'), findsOneWidget);
  });
}

class _FakeAssistantClient extends BackendClient {
  _FakeAssistantClient()
    : super(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test');

  final appliedItems = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> interpretAI(String question) async => {
    'items': [
      {
        'intent': 'task',
        'operation': 'update',
        'target_title': 'Write release notes',
        'changes': {'status': 'completed'},
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> applyAIActions(
    List<Map<String, dynamic>> items,
  ) async {
    appliedItems.addAll(items);
    return {'saved': items.length};
  }
}
