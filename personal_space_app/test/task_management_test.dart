import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/backend_client.dart';
import 'package:personal_space_app/tasks_page.dart';

void main() {
  testWidgets('tasks can be edited and cancelled from their existing menu', (
    tester,
  ) async {
    final client = _TaskBackendClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TasksPage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Draft report'), findsOneWidget);

    await tester.tap(find.byTooltip('Task status').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Updated report');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(client.tasks.single['title'], 'Updated report');

    await tester.tap(find.byTooltip('Task status').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelled'));
    await tester.pumpAndSettle();
    expect(client.tasks.single['status'], 'cancelled');
    expect(find.text('cancelled'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _TaskBackendClient extends BackendClient {
  _TaskBackendClient()
    : super(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test');

  final tasks = <Map<String, dynamic>>[
    {
      'id': 'task-1',
      'title': 'Draft report',
      'description': null,
      'due_at': DateTime.now().toUtc().toIso8601String(),
      'status': 'pending',
      'priority': 'normal',
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async =>
      resource == 'tasks' ? tasks : [];

  @override
  Future<List<Map<String, dynamic>>> listSubtasks(String taskId) async => [];

  @override
  Future<Map<String, dynamic>> update(
    String resource,
    String id,
    Map<String, dynamic> changes,
  ) async {
    final task = tasks.singleWhere((item) => item['id'] == id);
    task.addAll(changes);
    return task;
  }
}
