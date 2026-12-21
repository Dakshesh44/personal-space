/// Builds a reviewable 30-day study calendar from an explicit daily plan request.
class StudyMonthPlanner {
  static const topics = <String, List<String>>{
    'DSA': [
      'Arrays and complexity',
      'Strings and hashing',
      'Two pointers',
      'Sliding window',
      'Binary search',
      'Linked lists',
      'Stacks',
      'Queues and deques',
      'Recursion',
      'Backtracking',
      'Trees',
      'Binary search trees',
      'Tree traversal',
      'Heaps',
      'Tries',
      'Graph representation',
      'Breadth-first search',
      'Depth-first search',
      'Topological sorting',
      'Shortest paths',
      'Disjoint sets',
      'Greedy methods',
      'Dynamic programming basics',
      'Memoization',
      'Tabulation',
      'Knapsack patterns',
      'Subsequence problems',
      'Graph revision',
      'Mixed practice',
      'Timed practice and review',
    ],
    'Core Java': [
      'Classes and objects',
      'Encapsulation',
      'Inheritance',
      'Polymorphism',
      'Abstraction and interfaces',
      'Constructors and initialization',
      'Method overloading and overriding',
      'Packages and access modifiers',
      'Exceptions',
      'OOP practice project',
      'Collections',
      'Generics',
      'Streams and lambdas',
      'File I/O',
      'Threads and concurrency',
      'JVM and memory basics',
      'Java practice exercises',
      'Spring fundamentals',
      'Dependency injection',
      'Spring Boot basics',
      'Controllers and routing',
      'Service layers',
      'Data persistence',
      'Repository patterns',
      'Validation',
      'Error handling',
      'Unit testing',
      'Integration testing',
      'Build a REST application',
      'Review and improve the application',
    ],
    'Aptitude': [
      'Percentages',
      'Ratios',
      'Averages',
      'Profit and loss',
      'Time and work',
      'Speed and distance',
      'Number systems',
      'Probability',
      'Data interpretation',
      'Timed revision',
    ],
    'System Design': [
      'Requirements and constraints',
      'Capacity estimation',
      'API design',
      'Data modeling',
      'Caching concepts',
      'Load distribution',
      'Database choices',
      'Message queues',
      'Design a URL shortener',
      'Review a complete design',
    ],
    'SQL': [
      'SELECT and filtering',
      'Sorting and grouping',
      'Aggregate functions',
      'Joins',
      'Subqueries',
      'Common table expressions',
      'Window functions',
      'Indexes and query plans',
      'Practice reporting queries',
      'Timed revision',
    ],
  };

  static Map<String, dynamic>? propose({
    required String message,
    required List<Map<String, String>> history,
    required Map<String, List<Map<String, dynamic>>> records,
    required DateTime now,
  }) {
    final text = message.toLowerCase();
    final month = RegExp(r'\b(month|30 days|thirty days)\b').hasMatch(text);
    final daily = RegExp(
      r'\b(daily|day wise|day-wise|each day|per day|every day)\b',
    ).hasMatch(text);
    final calendar = RegExp(r'\b(calendar|calendars|goals|schedule)\b')
        .hasMatch(text);
    if (!month || !daily || !calendar) return null;

    final conversation = [
      ...history
          .skip(history.length > 12 ? history.length - 12 : 0)
          .map((item) => item['content'] ?? ''),
      message,
    ].join(' ').toLowerCase();
    bool mentions(String pattern) => RegExp(pattern).hasMatch(conversation);
    final selected = <String>[
      if (mentions(r'\bdsa\b|data structures?')) 'DSA',
      if (mentions(r'\bjava\b|\boops?\b')) 'Core Java',
      if (mentions(r'\baptitude\b')) 'Aptitude',
      if (mentions(r'\bsystem design\b')) 'System Design',
      if (mentions(r'\bsql\b')) 'SQL',
    ];
    // This planner handles the requested daily DSA/Java schedule. Other
    // schedules remain available through the general assistant.
    if (!selected.contains('DSA') || !selected.contains('Core Java')) {
      return null;
    }
    if (selected.isEmpty) {
      return {
        'message': 'Which subjects should I include in the 30-day calendar?',
        'actions': <Map<String, dynamic>>[],
      };
    }
    if (!['goals', 'events', 'plans'].every(records.containsKey)) {
      return {
        'message': 'I need the goals and calendar records to check the schedule. Please reconnect the backend and retry.',
        'actions': <Map<String, dynamic>>[],
      };
    }

    final start = DateTime(now.year, now.month, now.day + 1);
    final end = DateTime(now.year, now.month, now.day + 30);
    String date(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final actions = <Map<String, dynamic>>[];
    final reset = RegExp(r'\breset\b').hasMatch(text);
    if (reset) {
      for (final subject in selected) {
        final matches = records['goals']!.where((row) {
          final title = row['title']?.toString().toLowerCase().trim();
          return title == subject.toLowerCase() ||
              (subject == 'Core Java' && title == 'java') ||
              (subject == 'DSA' && title == 'data structures and algorithms');
        }).toList();
        final values = <String, dynamic>{
          'period': 'monthly',
          'target_date': date(end),
          'status': 'active',
        };
        if (matches.length == 1) {
          actions.add({
            'resource': 'goals',
            'operation': 'update',
            'id': matches.single['id'],
            'values': values,
          });
        } else if (matches.isEmpty) {
          actions.add({
            'resource': 'goals',
            'operation': 'create',
            'values': {'title': subject, ...values},
          });
        }
      }
    }

    final occupied = <(DateTime, DateTime)>[];
    for (final resource in ['events', 'plans']) {
      for (final row in records[resource]!) {
        final from = DateTime.tryParse(
          (row['start_at'] ?? row['planned_start'] ?? '').toString(),
        )?.toLocal();
        if (from == null) continue;
        final until = DateTime.tryParse(
          (row['end_at'] ?? row['planned_end'] ?? '').toString(),
        )?.toLocal();
        final minutes = row['duration_minutes'] ?? row['planned_minutes'];
        final to =
            until ??
            from.add(
              Duration(
                minutes: minutes is num && minutes > 0 ? minutes.toInt() : 60,
              ),
            );
        occupied.add((from, to));
      }
    }
    final dailySubjects = selected
        .where((s) => s == 'DSA' || s == 'Core Java')
        .toList();
    final rotating = selected.where((s) => !dailySubjects.contains(s)).toList();
    for (var day = 0; day < 30; day++) {
      final daySubjects = [
        ...dailySubjects,
        if (rotating.isNotEmpty) rotating[day % rotating.length],
      ];
      var slot = DateTime(start.year, start.month, start.day + day, 9);
      for (final subject in daySubjects) {
        while (occupied.any(
          (range) =>
              slot.isBefore(range.$2) &&
              slot.add(const Duration(minutes: 45)).isAfter(range.$1),
        )) {
          slot = slot.add(const Duration(minutes: 45));
        }
        final index = dailySubjects.contains(subject)
            ? day
            : (day ~/ rotating.length) % topics[subject]!.length;
        final topic = topics[subject]![index % topics[subject]!.length];
        final finish = slot.add(const Duration(minutes: 45));
        actions.add({
          'resource': 'events',
          'operation': 'create',
          'values': {
            'title': '$subject - $topic',
            'category': 'study',
            'start_at': slot.toUtc().toIso8601String(),
            'end_at': finish.toUtc().toIso8601String(),
            'duration_minutes': 45,
            'status': 'planned',
            'notes': 'Study the topic, practice, and review your notes.',
          },
        });
        occupied.add((slot, finish));
        slot = finish.add(const Duration(minutes: 15));
      }
    }
    return {
      'message':
          'Proposed 30 days from ${date(start)} to ${date(end)} for ${selected.join(', ')}. Each block is 45 minutes, starting at 9 AM where available, with 15-minute breaks. DSA and Core Java run daily, and other subjects rotate. Existing calendar records are preserved. Matching goals are updated only when you request a reset.',
      'actions': actions,
    };
  }
}
