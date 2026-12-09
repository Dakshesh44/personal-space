import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/analytics_page.dart';
import 'package:personal_space_app/backend_client.dart';
import 'package:personal_space_app/goals_page.dart';

void main() {
  testWidgets('analytics cards fit narrow and wide layouts', (tester) async {
    final client = _FeatureTestClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final width in [390.0, 520.0, 1280.0]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnalyticsPage(
              key: ValueKey(width),
              client: client,
              dataRevision: revision,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Analytics'), findsOneWidget);
      await tester.tap(find.text('Health'));
      await tester.pumpAndSettle();
      // The analytics page is scrollable; verify the Phase 6 wellbeing panel
      // remains reachable at each supported desktop width.
      await tester.ensureVisible(find.text('Health & Wellbeing'));
      expect(find.text('Health & Wellbeing'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('goal streak can be marked with one action and is refreshed', (
    tester,
  ) async {
    final client = _FeatureTestClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 1600);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GoalsPage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 day streak'), findsOneWidget);
    await tester.ensureVisible(find.text('Mark today done'));
    await tester.tap(find.text('Mark today done'));
    await tester.pumpAndSettle();

    expect(client.recordedActivities, hasLength(1));
    expect(client.recordedActivities.single['activity'], 'Daily check-in');
    expect(client.recordedActivities.single['duration_minutes'], 0);
    expect(client.recordedActivities.single['category'], 'goal_checkin');
    expect(find.text('1 day streak'), findsOneWidget);
    expect(find.text('Marked today'), findsOneWidget);
    expect(find.textContaining('Your streak is saved'), findsOneWidget);
  });

  testWidgets('analytics keeps usable metrics if one goal progress fails', (
    tester,
  ) async {
    final client = _FeatureTestClient()..failGoalProgress = true;
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnalyticsPage(client: client, dataRevision: revision),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Analytics'), findsOneWidget);
    await tester.tap(find.text('Study & goals'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Daily reading'));
    expect(find.text('Daily reading'), findsOneWidget);
    expect(find.textContaining('Progress unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('goals can be edited and deleted from the goal card', (
    tester,
  ) async {
    final client = _FeatureTestClient();
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GoalsPage(
            client: client,
            dataRevision: revision,
            onDataChanged: () => revision.value++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Goal options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Daily practice');
    await tester.tap(find.text('Save goal'));
    await tester.pumpAndSettle();
    expect(client.goal['title'], 'Daily practice');

    await tester.tap(find.byTooltip('Goal options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete goal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(client.goalExists, isFalse);
    expect(find.text('No goals'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FeatureTestClient extends BackendClient {
  _FeatureTestClient()
    : super(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test');

  final recordedActivities = <Map<String, dynamic>>[];
  bool failGoalProgress = false;

  final goal = <String, dynamic>{
    'id': 'goal-1',
    'title': 'Daily reading',
    'period': 'daily',
    'status': 'active',
    'description': 'Read every day',
    'target_date': null,
  };
  bool goalExists = true;

  @override
  Future<List<Map<String, dynamic>>> list(String resource) async {
    if (resource == 'goals') return goalExists ? [goal] : [];
    return [];
  }

  @override
  Future<Map<String, dynamic>> update(
    String resource,
    String id,
    Map<String, dynamic> changes,
  ) async {
    goal.addAll(changes);
    return goal;
  }

  @override
  Future<void> delete(String resource, String id) async {
    goalExists = false;
  }

  @override
  Future<Map<String, dynamic>> goalProgress(
    String goalId, {
    DateTime? today,
  }) async {
    if (failGoalProgress) throw Exception('Progress service unavailable');
    return {
      'goal_id': goalId,
      'activity_days': recordedActivities.isEmpty ? 0 : 1,
      'activity_count_today': recordedActivities.length,
      'current_streak': recordedActivities.isEmpty ? 0 : 1,
      'last_activity_date': recordedActivities.isEmpty
          ? null
          : DateTime.now().toIso8601String().substring(0, 10),
    };
  }

  @override
  Future<Map<String, dynamic>> studyDashboard({int days = 28}) async => {
    'period_days': days,
    'focus_minutes': 0,
    'goal_minutes': 0,
    'completed_actions': 0,
    'active_days': 0,
    'study_streak': 0,
    'daily': <Map<String, dynamic>>[],
    'subjects': <Map<String, dynamic>>[],
  };

  @override
  Future<Map<String, dynamic>> recordGoalActivity(
    String goalId, {
    required String activity,
    required DateTime occurredAt,
    required int durationMinutes,
    required String category,
  }) async {
    recordedActivities.add({
      'goal_id': goalId,
      'activity': activity,
      'occurred_at': occurredAt,
      'duration_minutes': durationMinutes,
      'category': category,
    });
    return recordedActivities.last;
  }
}
