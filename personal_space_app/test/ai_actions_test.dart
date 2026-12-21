import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:personal_space_app/assistant_page.dart';
import 'package:personal_space_app/backend_client.dart';
import 'package:personal_space_app/local_assistant.dart';

void main() {
  test('Groq requests omit sensitive saved records and fields', () async {
    final backend = _FakeAssistantClient();
    final transport = MockClient((request) async {
      expect(request.url.host, 'api.groq.com');
      expect(request.headers['Authorization'], 'Bearer test-key');
      expect(request.body, isNot(contains('private-description')));
      expect(request.body, isNot(contains('private-health-value')));
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode({'message': 'Ready', 'actions': []}),
              },
            },
          ],
        }),
        200,
      );
    });
    addTearDown(transport.close);
    final assistant = LocalAssistant(
      backend: backend,
      ollamaUrl: '',
      model: 'openai/gpt-oss-120b',
      provider: 'groq',
      groqKey: 'test-key',
      transport: transport,
    );
    final response = await assistant.ask('Review my tasks and health');
    expect(response['message'], 'Ready');
  });

  testWidgets('assistant requires confirmation before applying a task update', (
    tester,
  ) async {
    final client = _FakeAssistantClient();
    final transport = MockClient((request) async {
      if (request.url.path == '/api/tags') {
        return http.Response(
          jsonEncode({
            'models': [
              {'name': 'llama3.2:3b'},
            ],
          }),
          200,
        );
      }
      expect(request.url.path, '/api/chat');
      expect(jsonDecode(request.body)['model'], 'llama3.2:3b');
      return http.Response(
        jsonEncode({
          'message': {
            'content': jsonEncode({
              'message': 'Review this update.',
              'actions': [
                {
                  'resource': 'tasks',
                  'operation': 'update',
                  'id': 'task-1',
                  'values': {'status': 'completed'},
                },
              ],
            }),
          },
        }),
        200,
      );
    });
    addTearDown(transport.close);
    var dataChanges = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AssistantPage(
            client: client,
            transport: transport,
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
    await tester.pumpAndSettle();
    expect(client.appliedItems, hasLength(1));
    expect(client.appliedItems.single['status'], 'completed');
    expect(dataChanges, 1);
    expect(find.textContaining('Saved 1 change'), findsOneWidget);
  });
}

class _FakeAssistantClient extends BackendClient {
  _FakeAssistantClient()
    : super(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test');
  final appliedItems = <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async =>
      resource == 'tasks'
      ? [
          {
            'id': 'task-1',
            'title': 'Write release notes',
            'description': 'private-description',
          },
        ]
      : [];

  @override
  Future<Map<String, dynamic>> update(
    String resource,
    String id,
    Map<String, dynamic> changes,
  ) async {
    appliedItems.add(changes);
    return changes;
  }
}
