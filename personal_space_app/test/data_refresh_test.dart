import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/backend_client.dart';
import 'package:personal_space_app/dashboard_page.dart';

void main() {
  testWidgets('dashboard reloads when another page changes shared data', (
    tester,
  ) async {
    final client = _MemoryBackendClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    final calendarDate = ValueNotifier<DateTime>(DateTime.now());
    addTearDown(calendarDate.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          client: client,
          dataRevision: revision,
          calendarDate: calendarDate,
          onOpenAssistant: () {},
          onOpenGoals: () {},
          onOpenTasks: () {},
          onOpenExams: () {},
          onOpenCalendar: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Write release notes'), findsNothing);

    client.records['tasks']!.add({
      'id': 'task-1',
      'title': 'Write release notes',
      'status': 'pending',
      'priority': 'normal',
    });
    revision.value++;
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Write release notes'),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Write release notes'), findsOneWidget);
  });

  testWidgets('dashboard exposes local time and goal check-ins', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final client = _MemoryBackendClient();
    client.records['goals']!.add({
      'id': 'goal-1',
      'title': 'Daily reading',
      'status': 'active',
      'period': 'daily',
    });
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    final calendarDate = ValueNotifier<DateTime>(DateTime.now());
    addTearDown(calendarDate.dispose);
    var openedGoals = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardPage(
            client: client,
            dataRevision: revision,
            calendarDate: calendarDate,
            onOpenAssistant: () {},
            onOpenGoals: () => openedGoals = true,
            onOpenTasks: () {},
            onOpenExams: () {},
            onOpenCalendar: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            RegExp(r'\d{1,2}:\d{2}:\d{2} (AM|PM)').hasMatch(widget.data ?? ''),
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Daily reading'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Daily reading'), findsOneWidget);
    final checkInButton = find.byTooltip('Mark goal complete for today');
    await tester.ensureVisible(checkInButton);
    await tester.pumpAndSettle();
    expect(checkInButton, findsOneWidget);

    await tester.tap(checkInButton);
    await tester.pumpAndSettle();
    expect(client.recordedActivities, hasLength(1));
    expect(client.recordedActivities.single['goal_id'], 'goal-1');
    expect(client.recordedActivities.single['category'], 'goal_checkin');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Already checked in today'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('View all'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('View all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View all'));
    expect(openedGoals, isTrue);
  });
}

class _MemoryBackendClient extends BackendClient {
  _MemoryBackendClient()
    : super(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test');

  final records = <String, List<Map<String, dynamic>>>{
    'tasks': [],
    'goals': [],
    'events': [],
    'notes': [],
    'study': [],
  };
  final recordedActivities = <Map<String, dynamic>>[];
  final checkedInGoals = <String>{};

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async =>
      List<Map<String, dynamic>>.of(records[resource] ?? const []);

  @override
  Future<Map<String, dynamic>> goalProgress(
    String goalId, {
    DateTime? today,
  }) async => {
    'goal_id': goalId,
    'activity_days': checkedInGoals.contains(goalId) ? 1 : 0,
    'activity_count_today': checkedInGoals.contains(goalId) ? 1 : 0,
    'current_streak': checkedInGoals.contains(goalId) ? 1 : 0,
    'last_activity_date': null,
  };

  @override
  Future<Map<String, dynamic>> recordGoalActivity(
    String goalId, {
    required String activity,
    required DateTime occurredAt,
    required int durationMinutes,
    required String category,
  }) async {
    final record = {
      'goal_id': goalId,
      'activity': activity,
      'occurred_at': occurredAt,
      'duration_minutes': durationMinutes,
      'category': category,
    };
    recordedActivities.add(record);
    checkedInGoals.add(goalId);
    return record;
  }
}
