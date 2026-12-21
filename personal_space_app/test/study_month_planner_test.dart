import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/study_month_planner.dart';

void main() {
  test('daily study calendar rotates subjects and resets matching goals', () {
    final result = StudyMonthPlanner.propose(
      message: 'Start tomorrow, plan subjects day wise for a month. DSA and core Java daily, others alternately. Reset goals and add to calendars.',
      history: [
        {
          'role': 'assistant',
          'content': 'Your subjects are APTITUDE, System Design, SQL, DSA.',
        },
      ],
      records: {
        'goals': [
          {'id': 'g1', 'title': 'DSA', 'status': 'completed'},
        ],
        'events': [
          {
            'title': 'Existing',
            'start_at': DateTime(2026, 12, 21, 9).toUtc().toIso8601String(),
            'duration_minutes': 60,
          },
        ],
        'plans': [],
      },
      now: DateTime(2026, 12, 20),
    )!;
    final actions = result['actions'] as List;
    final events = actions.where((a) => a['resource'] == 'events').toList();
    expect(events, hasLength(90));
    expect(actions.where((a) => a['operation'] == 'update').single['id'], 'g1');
    expect(events.first['values']['title'], startsWith('DSA'));
    expect(
      DateTime.parse(events.first['values']['start_at'] as String)
          .toLocal()
          .hour,
      10,
    );
    expect(events[2]['values']['title'], startsWith('Aptitude'));
    expect(events[5]['values']['title'], startsWith('System Design'));
    expect(events[8]['values']['title'], startsWith('SQL'));
    expect(result['message'], contains('45 minutes'));
  });
}
