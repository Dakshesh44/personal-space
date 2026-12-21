// ignore_for_file: unused_element
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';
import 'focus_mode_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    required this.client,
    required this.dataRevision,
    required this.calendarDate,
    required this.onOpenAssistant,
    required this.onOpenGoals,
    required this.onOpenTasks,
    required this.onOpenExams,
    required this.onOpenCalendar,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final ValueNotifier<DateTime> calendarDate;
  final VoidCallback onOpenAssistant;
  final VoidCallback onOpenGoals;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenExams;
  final ValueChanged<DateTime> onOpenCalendar;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  static const _homeSectionKeys = <String>{
    'snapshot',
    'main_focus',
    'tasks',
    'schedule',
    'focus_timer',
    'goals',
    'routines',
    'calendar',
    'roadmaps',
  };
  static final Set<String> _visibleHomeSections = {
    'snapshot',
    'main_focus',
    'tasks',
    'schedule',
    'focus_timer',
    'goals',
    'routines',
    'calendar',
    'roadmaps',
  };
  late final Future<void> _homePreferencesReady;
  late Future<_DashboardData> _data;
  final Set<String> _checkingInGoals = {};
  final Set<String> _updatingTasks = {};

  @override
  void initState() {
    super.initState();
    _homePreferencesReady = _loadHomeSections();
    _data = _load();
    widget.dataRevision.addListener(_onDataChanged);
  }

  String get _homePreferencesPath {
    final appData =
        Platform.environment['APPDATA'] ??
        Platform.environment['XDG_CONFIG_HOME'] ??
        Directory.current.path;
    return '$appData${Platform.pathSeparator}Personal Space${Platform.pathSeparator}home_sections.json';
  }

  Future<void> _loadHomeSections() async {
    try {
      final file = File(_homePreferencesPath);
      if (await file.exists()) {
        final saved = (jsonDecode(await file.readAsString()) as List)
            .whereType<String>()
            .where(_homeSectionKeys.contains)
            .toSet();
        if (saved.isNotEmpty) {
          _visibleHomeSections
            ..clear()
            ..addAll(saved);
        }
      }
    } on Exception {
      // Keep the default Home layout if preferences are missing or unreadable.
    }
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataRevision != widget.dataRevision) {
      oldWidget.dataRevision.removeListener(_onDataChanged);
      widget.dataRevision.addListener(_onDataChanged);
      _refresh();
    }
  }

  @override
  void dispose() {
    widget.dataRevision.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    _refresh();
  }

  Future<_DashboardData> _load() async {
    final records = await Future.wait<List<Map<String, dynamic>>>([
      widget.client.list('tasks'),
      widget.client.list('goals'),
      widget.client.list('events'),
      _loadOptionalList('plans'),
      widget.client.list('notes'),
      _loadOptionalList('study'),
      widget.client.list('habits'),
      _loadOptionalList('exams'),
      _loadOptionalList('health-logs'),
    ]);
    final tasks = records[0];
    final goals = records[1];
    final events = records[2];
    final plans = records[3];
    final notes = records[4];
    final studySessions = records[5];
    final habits = records[6];
    final exams = records[7];
    final healthLogs = records[8];
    final examTopics = await Future.wait(
      exams.map((exam) async {
        try {
          return await widget.client.listTopics('${exam['id']}');
        } on Exception {
          return <Map<String, dynamic>>[];
        }
      }),
    );
    final examsWithTopics = [
      for (var i = 0; i < exams.length; i++)
        {...exams[i], 'topics': examTopics[i]},
    ];
    final progress = await Future.wait<Map<String, dynamic>>(
      goals.map(_loadGoalProgress),
    );
    Map<String, dynamic> todayProgress;
    try {
      todayProgress = await widget.client.get('progress/today');
    } on Exception {
      // The rest of Home remains useful if an older local backend does not
      // yet expose the accountability endpoint.
      todayProgress = const {};
    }
    return _DashboardData(
      tasks: tasks,
      goals: goals,
      events: [
        ...events,
        ...plans.map(
          (plan) => {
            ...plan,
            'start_at': plan['planned_start'],
            'duration_minutes': plan['planned_minutes'],
            'category': plan['category'],
          },
        ),
      ],
      notes: notes,
      studySessions: studySessions,
      goalProgress: progress,
      todayProgress: todayProgress,
      habits: habits,
      habitStreaks: await Future.wait(habits.map((h) => _loadHabitStreak(h))),
      exams: examsWithTopics,
      healthLogs: healthLogs,
    );
  }

  Future<List<Map<String, dynamic>>> _loadOptionalList(String resource) async {
    try {
      return await widget.client.list(resource);
    } on BackendException catch (error) {
      if (error.statusCode == 404) return [];
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _loadHabitStreak(
    Map<String, dynamic> habit,
  ) async {
    try {
      return await widget.client.habitStreak('${habit['id']}');
    } on Exception catch (e) {
      return {'habit_id': habit['id'], 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> _loadGoalProgress(
    Map<String, dynamic> goal,
  ) async {
    try {
      return await widget.client.goalProgress(
        '${goal['id']}',
        today: DateTime.now(),
      );
    } on Exception catch (error) {
      return {'goal_id': goal['id'], 'error': error.toString()};
    }
  }

  void _refresh() {
    setState(() {
      _data = _load();
    });
  }

  Future<void> _completeTask(Map<String, dynamic> task) async {
    final id = '${task['id']}';
    if (_updatingTasks.contains(id)) return;
    setState(() => _updatingTasks.add(id));
    try {
      await widget.client.update('tasks', id, {'status': 'completed'});
      _onDataChanged();
      if (mounted) showAppMessage(context, 'Task completed.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _updatingTasks.remove(id));
    }
  }

  Future<void> _rescheduleTask(Map<String, dynamic> task) async {
    final now = DateTime.now();
    final current = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && current.isAfter(now)
          ? current
          : now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
      helpText: 'Choose a new due date',
    );
    if (picked == null || !mounted) return;
    final dueAt = DateTime(picked.year, picked.month, picked.day, 17);
    final id = '${task['id']}';
    setState(() => _updatingTasks.add(id));
    try {
      await widget.client.update('tasks', id, {
        'due_at': dueAt.toUtc().toIso8601String(),
      });
      _onDataChanged();
      if (mounted) {
        showAppMessage(
          context,
          'Task moved to ${formatDate(dueAt.toIso8601String())}.',
        );
      }
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _updatingTasks.remove(id));
    }
  }

  Future<void> _customizeHome() async {
    await _homePreferencesReady;
    if (!mounted) return;
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _HomeSectionsDialog(selected: _visibleHomeSections),
    );
    if (result == null || !mounted) return;
    try {
      final file = File(_homePreferencesPath);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(result.toList()));
      if (!mounted) return;
      setState(() {
        _visibleHomeSections
          ..clear()
          ..addAll(result);
      });
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not save Home layout: $error',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    return FutureBuilder<_DashboardData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LoadFailure(
            message: snapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        if (!snapshot.hasData) {
          return const PageLoadingState();
        }

        final data = snapshot.data!;
        final openTasks =
            data.tasks
                .where(
                  (task) =>
                      task['status'] == 'pending' ||
                      task['status'] == 'in_progress',
                )
                .toList()
              ..sort((a, b) {
                final aDue =
                    DateTime.tryParse('${a['due_at'] ?? ''}') ?? DateTime(9999);
                final bDue =
                    DateTime.tryParse('${b['due_at'] ?? ''}') ?? DateTime(9999);
                final dueOrder = aDue.compareTo(bDue);
                if (dueOrder != 0) return dueOrder;
                final priority = {'high': 0, 'medium': 1, 'low': 2};
                return (priority[a['priority']?.toString()] ?? 1).compareTo(
                  priority[b['priority']?.toString()] ?? 1,
                );
              });
        final activeGoals = data.goals
            .where((goal) => goal['status'] == 'active')
            .toList(growable: false);
        final todayEvents = data.events
            .where((event) {
              final start = DateTime.tryParse('${event['start_at'] ?? ''}');
              if (start == null) return false;
              final local = start.toLocal();
              return local.year == now.year &&
                  local.month == now.month &&
                  local.day == now.day;
            })
            .toList(growable: false);
        final todayEventsSorted = [...todayEvents]
          ..sort((a, b) => '${a['start_at']}'.compareTo('${b['start_at']}'));
        final focusedToday = data.studySessions
            .where((session) {
              final started = DateTime.tryParse(
                '${session['started_at'] ?? ''}',
              )?.toLocal();
              return started != null && DateUtils.isSameDay(started, now);
            })
            .fold<int>(
              0,
              (total, session) =>
                  total +
                  (int.tryParse('${session['duration_minutes'] ?? 0}') ?? 0),
            );

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _QuickAddDialog(
                client: widget.client,
                onDataChanged: _onDataChanged,
              ),
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Quick Add'),
          ),
          body: RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: PageBody(
              padding: kPagePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: '$greeting.',
                    subtitle: 'Classes, tasks, focus time, and personal records in one place.',
                    action: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed: _customizeHome,
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: const Text('Customize'),
                        ),
                        IconButton(
                          tooltip: 'Refresh dashboard',
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                  ),
                  const _LiveClock(),
                  kSectionGap,
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final daySnapshot = _daySnapshotPanel(
                        tasks: openTasks.length,
                        classes: todayEvents.length,
                        focusMinutes: focusedToday,
                      );
                      final accountability = _accountabilityPanel(
                        data.todayProgress,
                        data.tasks,
                      );

                      final tasks = _taskPanel(data.tasks);
                      final focusTimer = _FocusTimerCard(
                        client: widget.client,
                        onDataChanged: _onDataChanged,
                        tasks: openTasks,
                        goals: activeGoals,
                        exams: data.exams,
                      );
                      final calendarPanel = _HomeCalendarPanel(
                        entries: _calendarEntries(data),
                        calendarDate: widget.calendarDate,
                        onOpenTasks: widget.onOpenTasks,
                        onOpenGoals: widget.onOpenGoals,
                        onOpenExams: widget.onOpenExams,
                        onOpenCalendar: widget.onOpenCalendar,
                      );
                      final roadmapsPanel = _roadmapProgressPanel(
                        data.todayProgress,
                      );

                      final schedule = _schedulePanel(todayEventsSorted);
                      final goals = _goalsPanel(activeGoals, data.goalProgress);
                      final activeHabits = data.habits
                          .where((h) => h['active'] == true)
                          .toList(growable: false);
                      final habitsPanel = _habitsPanel(
                        activeHabits,
                        data.habitStreaks,
                      );
                      final sections = <String, Widget>{
                        'snapshot': daySnapshot,
                        'main_focus': accountability,
                        'tasks': tasks,
                        'schedule': schedule,
                        'focus_timer': focusTimer,
                        'goals': goals,
                        'routines': habitsPanel,
                        'calendar': calendarPanel,
                        'roadmaps': roadmapsPanel,
                      };
                      const allKeys = [
                        'snapshot',
                        'main_focus',
                        'tasks',
                        'schedule',
                        'focus_timer',
                        'goals',
                        'routines',
                        'calendar',
                        'roadmaps',
                      ];
                      final visibleKeys = allKeys
                          .where(_visibleHomeSections.contains)
                          .toList();
                      if (constraints.maxWidth < 760) {
                        return _sectionColumn(sections, visibleKeys);
                      }

                      Widget tileRow(List<String> keys) {
                        final shown = keys
                            .where(_visibleHomeSections.contains)
                            .toList();
                        if (shown.isEmpty) return const SizedBox.shrink();
                        if (shown.length == 1) return sections[shown.single]!;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < shown.length; i++) ...[
                              if (i > 0) const SizedBox(width: 16),
                              Expanded(child: sections[shown[i]]!),
                            ],
                          ],
                        );
                      }

                      final rows = <Widget>[
                        tileRow(const ['snapshot', 'main_focus']),
                        tileRow(const ['tasks', 'schedule']),
                        if (_visibleHomeSections.contains('focus_timer'))
                          sections['focus_timer']!,
                        tileRow(const ['goals', 'routines']),
                        tileRow(const ['calendar', 'roadmaps']),
                      ];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final row in rows)
                            if (row is! SizedBox) ...[row, kSectionGap],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _daySnapshotPanel({
    required int tasks,
    required int classes,
    required int focusMinutes,
  }) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeading(
            title: 'Today at a glance',
            subtitle: 'A quick check of your study day',
            icon: Icons.today_rounded,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _SnapshotMetric(
                label: 'Open tasks',
                value: '$tasks',
                icon: Icons.checklist_rounded,
                color: appPurple,
              ),
              const SizedBox(width: 8),
              _SnapshotMetric(
                label: 'Items today',
                value: '$classes',
                icon: Icons.event_outlined,
                color: appCyan,
              ),
              const SizedBox(width: 8),
              _SnapshotMetric(
                label: 'Focused',
                value: _shortDuration(focusMinutes),
                icon: Icons.timer_outlined,
                color: appGreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionColumn(Map<String, Widget> sections, List<String> keys) {
    final visible = keys
        .where(_visibleHomeSections.contains)
        .where(sections.containsKey)
        .map((key) => sections[key]!)
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < visible.length; index++) ...[
          if (index > 0) kItemGap,
          visible[index],
        ],
      ],
    );
  }

  String _shortDuration(int minutes) =>
      minutes < 60 ? '${minutes}m' : '${minutes ~/ 60}h ${minutes % 60}m';

  List<_CalendarEntry> _calendarEntries(_DashboardData data) {
    final entries = <_CalendarEntry>[];
    for (final task in data.tasks) {
      final date = _calendarDay(task['due_at']);
      if (date == null) continue;
      entries.add(
        _CalendarEntry(
          date: date,
          title: task['title']?.toString() ?? 'Task',
          subtitle: 'Task · ${task['status'] ?? 'open'}',
          kind: 'task',
        ),
      );
    }
    for (final goal in data.goals) {
      final date = _calendarDay(goal['target_date']);
      if (date == null) continue;
      entries.add(
        _CalendarEntry(
          date: date,
          title: goal['title']?.toString() ?? 'Goal',
          subtitle: 'Goal · ${goal['status'] ?? 'active'}',
          kind: 'goal',
        ),
      );
    }
    for (final exam in data.exams) {
      final date = _calendarDay(exam['date']);
      if (date == null) continue;
      entries.add(
        _CalendarEntry(
          date: date,
          title: exam['title']?.toString() ?? 'Exam',
          subtitle: [
            'Exam',
            if (exam['subject']?.toString().trim().isNotEmpty == true)
              exam['subject'].toString(),
          ].join(' · '),
          kind: 'exam',
        ),
      );
    }
    for (final event in data.events) {
      if ((event['status'] ?? '').toString().toLowerCase() == 'cancelled') {
        continue;
      }
      final date = _calendarDay(event['start_at']);
      if (date == null) continue;
      final category = (event['category'] ?? 'Scheduled').toString();
      entries.add(
        _CalendarEntry(
          date: date,
          title: event['title']?.toString() ?? 'Scheduled item',
          subtitle: category.isEmpty ? 'Scheduled item' : category,
          kind: 'timeline',
        ),
      );
    }
    entries.sort((a, b) {
      final dateOrder = a.date.compareTo(b.date);
      return dateOrder != 0 ? dateOrder : a.title.compareTo(b.title);
    });
    return entries;
  }

  DateTime? _calendarDay(Object? value) {
    final raw = value?.toString().trim() ?? '';
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    final date = DateTime(year, month, day);
    return date.year == year && date.month == month && date.day == day
        ? date
        : null;
  }

  Widget _examsPanel(List<dynamic> exams) {
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime? calendarDate(Object? value) {
      final raw = value?.toString().trim() ?? '';
      final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
      if (match == null) return null;
      final year = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      final day = int.tryParse(match.group(3)!);
      if (year == null || month == null || day == null) return null;
      final date = DateTime(year, month, day);
      return date.year == year && date.month == month && date.day == day
          ? date
          : null;
    }

    final upcoming =
        exams.where((exam) {
          final status = exam['status']?.toString().toLowerCase();
          if (status == 'completed' || status == 'cancelled') return false;
          final date = calendarDate(exam['date']);
          return date == null || !DateUtils.dateOnly(date).isBefore(today);
        }).toList()..sort((a, b) {
          final aDate = calendarDate(a['date']) ?? DateTime(9999);
          final bDate = calendarDate(b['date']) ?? DateTime(9999);
          return aDate.compareTo(bDate);
        });
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            title: 'Upcoming Exams',
            subtitle: '${upcoming.length} scheduled',
            icon: Icons.school_rounded,
          ),
          const SizedBox(height: 8),
          if (upcoming.isEmpty)
            const EmptyState(
              icon: Icons.history_edu,
              title: 'No upcoming exams',
              message: 'Ready for study session.',
            )
          else
            for (final ex in upcoming.take(2))
              _DashboardRow(
                icon: Icons.bookmark_outline,
                color: appAmber,
                title: ex['title']?.toString() ?? 'Exam',
                subtitle: [
                  if (ex['subject']?.toString().trim().isNotEmpty == true)
                    ex['subject'].toString(),
                  formatDate(ex['date']),
                ].join(' · '),
              ),
        ],
      ),
    );
  }

  Widget _roadmapProgressPanel(Map<String, dynamic> progress) {
    final attention = progress['attention'] as List? ?? [];
    final summary = attention.isEmpty
        ? 'On track'
        : '${attention.length} need attention';
    return Panel(
      padding: 0,
      child: Material(
        color: appPanel,
        borderRadius: BorderRadius.circular(appRadiusLg),
        child: ExpansionTile(
          leading: const Icon(Icons.map_outlined, color: appCyan),
          title: const Text('Roadmap progress'),
          subtitle: Text(summary),
          initiallyExpanded: false,
          childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                attention.isEmpty
                    ? 'All milestones are on track.'
                    : '${attention.length} milestones require attention.',
                style: TextStyle(
                  fontSize: 13,
                  color: attention.isEmpty ? appGreen : appAmber,
                ),
              ),
            ),
            if (attention.isNotEmpty) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(
                value: 0.7,
                color: appAmber,
                backgroundColor: appPanelLight,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _taskPanel(List<Map<String, dynamic>> allTasks) {
    final tasks = allTasks
        .where(
          (task) =>
              task['status'] == 'pending' || task['status'] == 'in_progress',
        )
        .toList();
    final now = DateUtils.dateOnly(DateTime.now());
    final tomorrow = now.add(const Duration(days: 1));
    final overdue = tasks.where((task) {
      final due = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
      return due != null && DateUtils.dateOnly(due).isBefore(now);
    }).length;
    final planned = tasks.where((task) {
      final due = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
      return due != null && !DateUtils.dateOnly(due).isBefore(tomorrow);
    }).length;
    final completed = allTasks
        .where((task) => task['status'] == 'completed')
        .length;
    final visible = tasks.take(5).toList(growable: false);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            title: 'Next actions',
            subtitle: tasks.isEmpty
                ? 'Nothing needs attention'
                : '${tasks.length} open · $overdue overdue · $planned upcoming · $completed completed',
            icon: Icons.checklist_rounded,
          ),
          const SizedBox(height: 8),
          if (tasks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _TaskCountChip(
                    label: 'Overdue',
                    count: overdue,
                    color: appRed,
                  ),
                  _TaskCountChip(
                    label: 'Upcoming',
                    count: planned,
                    color: appCyan,
                  ),
                  _TaskCountChip(
                    label: 'Completed',
                    count: completed,
                    color: appGreen,
                  ),
                ],
              ),
            ),
          if (visible.isEmpty)
            const EmptyState(
              icon: Icons.done_all_rounded,
              title: 'All caught up',
              message: 'Add a task when something needs your attention.',
            )
          else
            for (final task in visible)
              _DashboardRow(
                icon: Icons.circle_outlined,
                color: _priorityColor(task['priority']?.toString()),
                title: task['title']?.toString() ?? 'Untitled task',
                subtitle: task['due_at'] == null
                    ? 'No due date'
                    : 'Due ${formatDateTime(task['due_at'])}',
                trailing: _updatingTasks.contains('${task['id']}')
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : PopupMenuButton<String>(
                        tooltip: 'Task actions',
                        onSelected: (action) {
                          if (action == 'complete') _completeTask(task);
                          if (action == 'reschedule') _rescheduleTask(task);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'complete',
                            child: ListTile(
                              leading: Icon(Icons.check_circle_outline),
                              title: Text('Mark complete'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'reschedule',
                            child: ListTile(
                              leading: Icon(Icons.event_repeat_outlined),
                              title: Text('Move due date'),
                            ),
                          ),
                        ],
                      ),
              ),
          if (tasks.isNotEmpty ||
              allTasks.any((task) => task['status'] == 'completed'))
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: widget.onOpenTasks,
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: Text('View all ${allTasks.length} tasks'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _accountabilityPanel(
    Map<String, dynamic> progress,
    List<Map<String, dynamic>> tasks,
  ) {
    final target = progress['primary_next_action'] as Map?;
    final attention = progress['attention'] as List? ?? const [];
    final today = DateUtils.dateOnly(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    final open = tasks.where(
      (task) => task['status'] == 'pending' || task['status'] == 'in_progress',
    );
    final overdue = open.where((task) {
      final due = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
      return due != null && DateUtils.dateOnly(due).isBefore(today);
    }).length;
    final upcoming = open.where((task) {
      final due = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
      return due != null && !DateUtils.dateOnly(due).isBefore(tomorrow);
    }).length;
    final completed = tasks
        .where((task) => task['status'] == 'completed')
        .length;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            title: 'Your plan at a glance',
            subtitle: 'Keep today and the next steps visible',
            icon: Icons.calendar_month_rounded,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _TaskCountChip(label: 'Overdue', count: overdue, color: appRed),
              _TaskCountChip(
                label: 'Upcoming',
                count: upcoming,
                color: appCyan,
              ),
              _TaskCountChip(
                label: 'Completed',
                count: completed,
                color: appGreen,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            target?['title']?.toString() ??
                'No roadmap action is scheduled today.',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (attention.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${attention.length} roadmap${attention.length == 1 ? '' : 's'} needs attention.',
              style: const TextStyle(color: Colors.orangeAccent),
            ),
          ],
        ],
      ),
    );
  }

  Widget _schedulePanel(List<Map<String, dynamic>> events) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            title: 'Today’s timeline',
            subtitle:
                '${events.length} scheduled item${events.length == 1 ? '' : 's'}',
            icon: Icons.calendar_month_rounded,
          ),
          const SizedBox(height: 8),
          if (events.isEmpty)
            const EmptyState(
              icon: Icons.wb_sunny_outlined,
              title: 'Nothing scheduled',
              message: 'Your day has room to breathe.',
            )
          else
            for (final event in events.take(3))
              _DashboardRow(
                icon: Icons.schedule_rounded,
                color: appCyan,
                title: event['title']?.toString() ?? 'Untitled event',
                subtitle: formatDateTime(event['start_at']),
              ),
        ],
      ),
    );
  }

  Future<void> _checkInGoal(
    Map<String, dynamic> goal,
    Map<String, dynamic> progress,
  ) async {
    final goalId = '${goal['id']}';
    if (_checkingInGoals.contains(goalId)) return;
    final checkedIn =
        int.tryParse('${progress['activity_count_today'] ?? 0}') ?? 0;
    if (checkedIn > 0) return;
    setState(() => _checkingInGoals.add(goalId));
    try {
      await widget.client.recordGoalActivity(
        goalId,
        activity: 'Daily check-in',
        occurredAt: DateTime.now(),
        durationMinutes: 0,
        category: 'goal_checkin',
      );
      _onDataChanged();
      if (mounted) {
        showAppMessage(context, 'Today marked complete. Your streak is saved.');
      }
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(context, error.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _checkingInGoals.remove(goalId));
    }
  }

  Widget _goalsPanel(
    List<Map<String, dynamic>> goals,
    List<Map<String, dynamic>> goalProgress,
  ) {
    final visible = goals.take(3).toList(growable: false);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            title: 'Active goals',
            subtitle:
                '${goals.length} goal${goals.length == 1 ? '' : 's'} in progress',
            icon: Icons.track_changes_rounded,
            action: TextButton(
              onPressed: widget.onOpenGoals,
              child: const Text('View all'),
            ),
          ),
          const SizedBox(height: 8),
          if (goals.length > visible.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${goals.length - visible.length} more goal${goals.length - visible.length == 1 ? '' : 's'} available in Goals',
                style: const TextStyle(color: appMuted, fontSize: 12),
              ),
            ),
          if (visible.isEmpty)
            const EmptyState(
              icon: Icons.flag_outlined,
              title: 'No active goals',
              message: 'Create a goal to keep your longer-term plans visible.',
            )
          else
            for (final goal in visible)
              _DashboardRow(
                icon: Icons.flag_outlined,
                color: appCyan,
                title: goal['title']?.toString() ?? 'Untitled goal',
                subtitle: [
                  goal['period']?.toString() ?? 'goal',
                  if (goal['target_date'] != null) 'due ${goal['target_date']}',
                  if (goalProgress.length > goals.indexOf(goal) &&
                      goalProgress[goals.indexOf(goal)]['error'] == null)
                    '${goalProgress[goals.indexOf(goal)]['current_streak'] ?? 0} day streak',
                  if (goalProgress.length > goals.indexOf(goal) &&
                      goalProgress[goals.indexOf(goal)]['error'] != null)
                    'streak unavailable',
                ].join(' · '),
                onTap: widget.onOpenGoals,
                trailing: _checkingInGoals.contains('${goal['id']}')
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        tooltip:
                            goalProgress.length > goals.indexOf(goal) &&
                                (int.tryParse(
                                          '${goalProgress[goals.indexOf(goal)]['activity_count_today'] ?? 0}',
                                        ) ??
                                        0) >
                                    0
                            ? 'Already checked in today'
                            : 'Mark goal complete for today',
                        onPressed:
                            goalProgress.length > goals.indexOf(goal) &&
                                (int.tryParse(
                                          '${goalProgress[goals.indexOf(goal)]['activity_count_today'] ?? 0}',
                                        ) ??
                                        0) >
                                    0
                            ? null
                            : () => _checkInGoal(
                                goal,
                                goalProgress[goals.indexOf(goal)],
                              ),
                        icon: Icon(
                          goalProgress.length > goals.indexOf(goal) &&
                                  (int.tryParse(
                                            '${goalProgress[goals.indexOf(goal)]['activity_count_today'] ?? 0}',
                                          ) ??
                                          0) >
                                      0
                              ? Icons.check_circle_rounded
                              : Icons.add_task_rounded,
                          color: appCyan,
                        ),
                      ),
              ),
        ],
      ),
    );
  }

  Color _priorityColor(String? priority) {
    return switch (priority) {
      'high' => Colors.redAccent,
      'low' => appGreen,
      _ => appPurple,
    };
  }

  Future<void> _checkInHabit(
    Map<String, dynamic> habit,
    Map<String, dynamic>? streakData,
  ) async {
    final habitId = '${habit['id']}';
    if (_checkingInGoals.contains(habitId)) return;

    // Check if logged today
    if (streakData != null) {
      final lastLogStr = streakData['last_log_date']?.toString();
      if (lastLogStr != null) {
        final last = DateTime.tryParse(lastLogStr);
        final now = DateTime.now();
        if (last != null &&
            last.year == now.year &&
            last.month == now.month &&
            last.day == now.day) {
          return;
        }
      }
    }

    setState(() => _checkingInGoals.add(habitId));
    try {
      await widget.client.logHabit(habitId);
      _onDataChanged();
      if (mounted) {
        showAppMessage(context, 'Habit logged. Keep the streak going!');
      }
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _checkingInGoals.remove(habitId));
    }
  }

  Widget _habitsPanel(
    List<Map<String, dynamic>> habits,
    List<Map<String, dynamic>> streaks,
  ) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            title: 'Daily Habits',
            subtitle:
                '${habits.length} run${habits.length == 1 ? '' : 's'} routines',
            icon: Icons.repeat_rounded,
          ),
          const SizedBox(height: 8),
          if (habits.isEmpty)
            const EmptyState(
              icon: Icons.done_all_rounded,
              title: 'No routines scheduled',
              message: 'Check Goals to configure habits.',
            )
          else
            for (
              var i = 0;
              i < (habits.length > 3 ? 3 : habits.length);
              i++
            ) ...[
              Builder(
                builder: (context) {
                  final habit = habits[i];
                  final streakData =
                      streaks.length > i && streaks[i]['error'] == null
                      ? streaks[i]
                      : null;

                  var doneToday = false;
                  if (streakData != null) {
                    final lastLogStr = streakData['last_log_date']?.toString();
                    if (lastLogStr != null) {
                      final last = DateTime.tryParse(lastLogStr);
                      final now = DateTime.now();
                      if (last != null &&
                          last.year == now.year &&
                          last.month == now.month &&
                          last.day == now.day) {
                        doneToday = true;
                      }
                    }
                  }
                  final isLogging = _checkingInGoals.contains('${habit['id']}');

                  return _DashboardRow(
                    icon: doneToday
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    color: Colors.orangeAccent,
                    title: habit['name']?.toString() ?? 'Habit',
                    subtitle: streakData == null
                        ? 'Streak unavailable'
                        : '${streakData['current_streak'] ?? 0} streak',
                    trailing: isLogging
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : IconButton(
                            tooltip: doneToday ? 'Completed' : 'Log habit',
                            onPressed: doneToday
                                ? null
                                : () => _checkInHabit(habit, streakData),
                            icon: Icon(
                              doneToday
                                  ? Icons.check_circle
                                  : Icons.check_circle_outline,
                              color: Colors.orangeAccent,
                            ),
                          ),
                  );
                },
              ),
            ],
          if (habits.length > 3)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'More routines are available in Goals.',
                style: TextStyle(color: appMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _FocusTimerCard extends StatefulWidget {
  const _FocusTimerCard({
    required this.client,
    required this.onDataChanged,
    required this.tasks,
    required this.goals,
    required this.exams,
  });

  final BackendClient client;
  final VoidCallback onDataChanged;
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> goals;
  final List<Map<String, dynamic>> exams;

  @override
  State<_FocusTimerCard> createState() => _FocusTimerCardState();
}

class _FocusTimerCardState extends State<_FocusTimerCard> {
  int _countdownMinutes = 25;
  bool _countdownMode = true;
  String? _focusTarget;
  final TextEditingController _customFocusController = TextEditingController();

  bool get _canStartFocus =>
      _focusTarget != 'custom' || _customFocusController.text.trim().isNotEmpty;

  @override
  void dispose() {
    _customFocusController.dispose();
    super.dispose();
  }

  String _examLabel(Map<String, dynamic> exam) {
    final title = '${exam['title'] ?? ''}'.trim();
    final subject = '${exam['subject'] ?? ''}'.trim();
    final examTitle = title.isEmpty ? 'Untitled exam' : title;
    if (subject.isEmpty || subject.toLowerCase() == examTitle.toLowerCase()) {
      return examTitle;
    }
    return '$examTitle · $subject';
  }

  String get _focusSubject {
    final value = _focusTarget;
    if (value == null) return 'Personal focus session';
    if (value == 'custom') {
      final custom = _customFocusController.text.trim();
      return custom.isEmpty ? 'Custom focus session' : custom;
    }
    final parts = value.split(':');
    final isExamTopic = parts.first == 'examtopic' && parts.length == 3;
    final recordId = isExamTopic ? parts[1] : parts.last;
    final collection = switch (parts.first) {
      'task' => widget.tasks,
      'goal' => widget.goals,
      'exam' || 'examtopic' => widget.exams,
      _ => const <Map<String, dynamic>>[],
    };
    final selected = collection.where((record) => record['id'] == recordId);
    if (selected.isEmpty) return 'Personal focus session';
    final record = selected.first;
    if (isExamTopic) {
      final topics = record['topics'] as List<Map<String, dynamic>>? ?? [];
      final topic = topics.where((item) => item['id'] == parts[2]);
      if (topic.isNotEmpty) {
        return 'Exam: ${_examLabel(record)} · ${topic.first['title']}';
      }
    }
    final kind = switch (parts.first) {
      'task' => 'Task',
      'goal' => 'Goal',
      _ => 'Exam',
    };
    return parts.first == 'exam'
        ? 'Exam: ${_examLabel(record)}'
        : '$kind: ${record['title']}';
  }

  Future<void> _startFocus() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => FocusModePage(
          client: widget.client,
          subject: _focusSubject,
          countdown: _countdownMode,
          minutes: _countdownMinutes,
          goalId: _focusTarget?.startsWith('goal:') == true
              ? _focusTarget!.split(':').last
              : null,
          taskId: _focusTarget?.startsWith('task:') == true
              ? _focusTarget!.split(':').last
              : null,
        ),
      ),
    );
    if (saved == true && mounted) {
      widget.onDataChanged();
      showAppMessage(context, 'Focus session saved to your timeline.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeading(
            title: 'Focus timer',
            subtitle: 'Track a session and save it to your local database.',
            icon: Icons.timer_outlined,
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: true,
                icon: Icon(Icons.hourglass_bottom_rounded),
                label: Text('Countdown'),
              ),
              ButtonSegment(
                value: false,
                icon: Icon(Icons.timer_outlined),
                label: Text('Stopwatch'),
              ),
            ],
            selected: {_countdownMode},
            onSelectionChanged: (value) =>
                setState(() => _countdownMode = value.first),
          ),
          if (_countdownMode) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (final duration in const [15, 25, 50])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Center(child: Text('$duration min')),
                        selected: _countdownMinutes == duration,
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _countdownMinutes = duration),
                      ),
                    ),
                  ),
                IconButton.filledTonal(
                  tooltip: 'Set a custom focus period',
                  onPressed: () async {
                    final customMinutes = await showDialog<int>(
                      context: context,
                      builder: (context) => _DashboardFocusDurationDialog(
                        initialMinutes: _countdownMinutes,
                      ),
                    );
                    if (customMinutes != null && mounted) {
                      setState(() => _countdownMinutes = customMinutes);
                    }
                  },
                  icon: const Icon(Icons.tune_rounded),
                ),
              ],
            ),
            if (![15, 25, 50].contains(_countdownMinutes))
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text(
                  'Custom focus: $_countdownMinutes minutes',
                  style: const TextStyle(color: appMuted, fontSize: 12),
                ),
              ),
          ],
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _focusTarget,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Focus on a task, goal, or exam',
              prefixIcon: Icon(Icons.center_focus_strong_rounded),
              isDense: true,
            ),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('Personal focus session'),
              ),
              const DropdownMenuItem<String>(
                value: 'custom',
                child: Text('Custom activity…'),
              ),
              for (final task in widget.tasks)
                DropdownMenuItem<String>(
                  value: 'task:${task['id']}',
                  child: Text(
                    'Task: ${task['title']}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              for (final goal in widget.goals)
                DropdownMenuItem<String>(
                  value: 'goal:${goal['id']}',
                  child: Text(
                    'Goal: ${goal['title']}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              for (final exam in widget.exams)
                DropdownMenuItem<String>(
                  value: 'exam:${exam['id']}',
                  child: Text(
                    'Exam: ${_examLabel(exam)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => setState(() => _focusTarget = value),
          ),
          if (_focusTarget == 'custom') ...[
            const SizedBox(height: 8),
            TextField(
              controller: _customFocusController,
              autofocus: true,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'What are you working on?',
                hintText: 'e.g. Review chapter 4 notes',
                prefixIcon: Icon(Icons.edit_note_rounded),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _canStartFocus ? _startFocus : null,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start full-screen focus'),
          ),
        ],
      ),
    );
  }
}

class _CalendarEntry {
  const _CalendarEntry({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.kind,
  });
  final DateTime date;
  final String title;
  final String subtitle;
  final String kind;
}

class _HomeCalendarPanel extends StatefulWidget {
  const _HomeCalendarPanel({
    required this.entries,
    required this.calendarDate,
    required this.onOpenTasks,
    required this.onOpenGoals,
    required this.onOpenExams,
    required this.onOpenCalendar,
  });
  final List<_CalendarEntry> entries;
  final ValueNotifier<DateTime> calendarDate;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenGoals;
  final VoidCallback onOpenExams;
  final ValueChanged<DateTime> onOpenCalendar;
  @override
  State<_HomeCalendarPanel> createState() => _HomeCalendarPanelState();
}

class _HomeCalendarPanelState extends State<_HomeCalendarPanel> {
  @override
  void initState() {
    super.initState();
    widget.calendarDate.addListener(_onCalendarDateChanged);
  }

  @override
  void didUpdateWidget(covariant _HomeCalendarPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.calendarDate != widget.calendarDate) {
      oldWidget.calendarDate.removeListener(_onCalendarDateChanged);
      widget.calendarDate.addListener(_onCalendarDateChanged);
    }
  }

  @override
  void dispose() {
    widget.calendarDate.removeListener(_onCalendarDateChanged);
    super.dispose();
  }

  void _onCalendarDateChanged() {
    if (mounted) setState(() {});
  }

  List<_CalendarEntry> _items(DateTime date) => widget.entries
      .where((entry) => DateUtils.isSameDay(entry.date, date))
      .toList();
  VoidCallback _navigationFor(_CalendarEntry entry) => switch (entry.kind) {
    'task' => widget.onOpenTasks,
    'goal' => widget.onOpenGoals,
    'exam' => widget.onOpenExams,
    _ => () => widget.onOpenCalendar(entry.date),
  };
  Future<void> _openCalendar([DateTime? day]) async {
    widget.onOpenCalendar(day ?? widget.calendarDate.value);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.calendarDate.value;
    final month = DateTime(selected.year, selected.month);
    final selectedItems = _items(selected);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_rounded, color: appCyan),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your calendar',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Text(
                      'Events, deadlines, exams & goals',
                      style: TextStyle(color: appMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Open full calendar',
                onPressed: _openCalendar,
                icon: const Icon(Icons.open_in_full_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _CalendarMonthGrid(
            month: month,
            selected: selected,
            entries: widget.entries,
            cellHeight: 29,
            onMonthChanged: (month) =>
                widget.calendarDate.value = DateTime(month.year, month.month),
            onSelect: (day) {
              widget.calendarDate.value = day;
              _openCalendar(day);
            },
          ),
          const Divider(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  _calendarDateLabel(selected),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${selectedItems.length} items',
                style: const TextStyle(color: appMuted, fontSize: 12),
              ),
            ],
          ),
          if (selectedItems.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8, bottom: 2),
              child: Text(
                'Nothing scheduled for this date.',
                style: TextStyle(color: appMuted, fontSize: 12),
              ),
            )
          else
            for (final entry in selectedItems.take(2))
              _CalendarAgendaRow(entry: entry, onTap: _navigationFor(entry)),
        ],
      ),
    );
  }
}

class _ExpandedHomeCalendarDialog extends StatefulWidget {
  const _ExpandedHomeCalendarDialog({
    required this.entries,
    required this.initialDate,
    required this.onOpenTasks,
    required this.onOpenGoals,
    required this.onOpenExams,
    required this.onOpenCalendar,
  });
  final List<_CalendarEntry> entries;
  final DateTime initialDate;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenGoals;
  final VoidCallback onOpenExams;
  final ValueChanged<DateTime> onOpenCalendar;
  @override
  State<_ExpandedHomeCalendarDialog> createState() =>
      _ExpandedHomeCalendarDialogState();
}

class _ExpandedHomeCalendarDialogState
    extends State<_ExpandedHomeCalendarDialog> {
  late DateTime _selected = widget.initialDate;
  late DateTime _month = DateTime(_selected.year, _selected.month);
  List<_CalendarEntry> get _selectedItems => widget.entries
      .where((entry) => DateUtils.isSameDay(entry.date, _selected))
      .toList();
  VoidCallback _navigationFor(_CalendarEntry entry) => switch (entry.kind) {
    'task' => widget.onOpenTasks,
    'goal' => widget.onOpenGoals,
    'exam' => widget.onOpenExams,
    _ => () => widget.onOpenCalendar(entry.date),
  };
  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width >= 900;
    final calendar = _CalendarMonthGrid(
      month: _month,
      selected: _selected,
      entries: widget.entries,
      cellHeight: wide ? 58 : 40,
      onMonthChanged: (month) => setState(() {
        _month = month;
        _selected = DateTime(month.year, month.month);
      }),
      onSelect: (day) => setState(() => _selected = day),
    );
    final agenda = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _calendarDateLabel(_selected),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (_selectedItems.isEmpty)
          const Expanded(
            child: Center(
              child: Text(
                'Nothing is scheduled for this date.',
                style: TextStyle(color: appMuted),
              ),
            ),
          )
        else
          Expanded(
            child: ListView(
              children: [
                for (final entry in _selectedItems)
                  _CalendarAgendaRow(
                    entry: entry,
                    onTap: () {
                      Navigator.pop(context);
                      _navigationFor(entry)();
                    },
                    expanded: true,
                  ),
              ],
            ),
          ),
      ],
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: (screen.width - 48).clamp(320, 1040).toDouble(),
        height: (screen.height - 48).clamp(400, 700).toDouble(),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.calendar_month_rounded, color: appCyan),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Calendar',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close calendar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: calendar),
                          const SizedBox(width: 24),
                          const VerticalDivider(width: 1),
                          const SizedBox(width: 20),
                          Expanded(child: agenda),
                        ],
                      )
                    : Column(
                        children: [
                          calendar,
                          const SizedBox(height: 12),
                          Expanded(child: agenda),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarMonthGrid extends StatelessWidget {
  const _CalendarMonthGrid({
    required this.month,
    required this.selected,
    required this.entries,
    required this.cellHeight,
    required this.onMonthChanged,
    required this.onSelect,
  });
  final DateTime month;
  final DateTime selected;
  final List<_CalendarEntry> entries;
  final double cellHeight;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onSelect;
  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(month.year, month.month, 1);
    final leadingDays = firstDay.weekday - 1;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final cellCount = ((leadingDays + daysInMonth + 6) ~/ 7) * 7;
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () =>
                  onMonthChanged(DateTime(month.year, month.month - 1)),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Center(
                child: Text(
                  MaterialLocalizations.of(context).formatMonthYear(month),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () =>
                  onMonthChanged(DateTime(month.year, month.month + 1)),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            for (final day in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                  child: Text(
                    day,
                    style: const TextStyle(
                      color: appMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cellCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: cellHeight,
          ),
          itemBuilder: (context, index) {
            final dayNumber = index - leadingDays + 1;
            if (dayNumber < 1 || dayNumber > daysInMonth) {
              return const SizedBox.shrink();
            }
            final day = DateTime(month.year, month.month, dayNumber);
            final hasEntries = entries.any(
              (entry) => DateUtils.isSameDay(entry.date, day),
            );
            final isSelected = DateUtils.isSameDay(selected, day);
            final isToday = DateUtils.isSameDay(DateTime.now(), day);
            return Center(
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => onSelect(day),
                child: Container(
                  width: cellHeight - 2,
                  height: cellHeight - 2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected
                        ? appPurple
                        : isToday
                        ? appPurple.withValues(alpha: 0.16)
                        : Colors.transparent,
                    border: isToday && !isSelected
                        ? Border.all(color: appPurple)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        dayNumber.toString(),
                        style: TextStyle(
                          fontSize: cellHeight < 35 ? 11 : 13,
                          color: isSelected ? Colors.white : null,
                        ),
                      ),
                      if (hasEntries)
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.white : appCyan,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _CalendarAgendaRow extends StatelessWidget {
  const _CalendarAgendaRow({
    required this.entry,
    required this.onTap,
    this.expanded = false,
  });
  final _CalendarEntry entry;
  final VoidCallback onTap;
  final bool expanded;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (entry.kind) {
      'task' => (Icons.checklist_rounded, appCyan),
      'exam' => (Icons.school_rounded, appPurple),
      'goal' => (Icons.track_changes_rounded, appCyan),
      _ => (Icons.event_rounded, appGreen),
    };
    return ListTile(
      dense: !expanded,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        entry.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.arrow_forward_rounded, size: 17),
      onTap: onTap,
    );
  }
}

String _calendarDateLabel(DateTime day) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${weekdays[day.weekday - 1]}, ${day.day} ${months[day.month - 1]} ${day.year}';
}

class _DashboardData {
  const _DashboardData({
    required this.tasks,
    required this.goals,
    required this.events,
    required this.notes,
    required this.studySessions,
    required this.goalProgress,
    required this.todayProgress,
    required this.habits,
    required this.habitStreaks,
    required this.exams,
    required this.healthLogs,
  });

  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> goals;
  final List<Map<String, dynamic>> events;
  final List<Map<String, dynamic>> notes;
  final List<Map<String, dynamic>> studySessions;
  final List<Map<String, dynamic>> goalProgress;
  final Map<String, dynamic> todayProgress;
  final List<Map<String, dynamic>> habits;
  final List<Map<String, dynamic>> habitStreaks;
  final List<Map<String, dynamic>> exams;
  final List<Map<String, dynamic>> healthLogs;
}

class _HomeSectionsDialog extends StatefulWidget {
  const _HomeSectionsDialog({required this.selected});

  final Set<String> selected;

  @override
  State<_HomeSectionsDialog> createState() => _HomeSectionsDialogState();
}

class _HomeSectionsDialogState extends State<_HomeSectionsDialog> {
  static const _labels = <String, String>{
    'snapshot': 'Today at a glance',
    'main_focus': 'Today’s main focus',
    'tasks': 'Next actions',
    'schedule': 'Today’s timeline',
    'focus_timer': 'Focus timer',
    'goals': 'Active goals',
    'routines': 'Daily routines',
    'calendar': 'Calendar',
    'roadmaps': 'Roadmap progress',
  };

  late final Set<String> _selected = {...widget.selected};

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Choose what Home shows'),
    content: SizedBox(
      width: 400,
      child: ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Hide sections you do not need today. You can bring them back here.',
              style: TextStyle(color: appMuted),
            ),
          ),
          for (final entry in _labels.entries)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(entry.value),
              value: _selected.contains(entry.key),
              onChanged: !_selected.contains(entry.key) || _selected.length > 1
                  ? (checked) => setState(() {
                      if (checked == true) {
                        _selected.add(entry.key);
                      } else {
                        _selected.remove(entry.key);
                      }
                    })
                  : null,
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => setState(() => _selected.addAll(_labels.keys)),
        child: const Text('Show all'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _selected),
        child: const Text('Done'),
      ),
    ],
  );
}

class _DashboardFocusDurationDialog extends StatefulWidget {
  const _DashboardFocusDurationDialog({required this.initialMinutes});

  final int initialMinutes;

  @override
  State<_DashboardFocusDurationDialog> createState() =>
      _DashboardFocusDurationDialogState();
}

class _DashboardFocusDurationDialogState
    extends State<_DashboardFocusDurationDialog> {
  late final TextEditingController _minutes = TextEditingController(
    text: '${widget.initialMinutes}',
  );

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Choose a focus duration'),
    content: SizedBox(
      width: 320,
      child: TextField(
        controller: _minutes,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Minutes (1–180)'),
        onSubmitted: (_) => _save(context),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => _save(context),
        child: const Text('Set duration'),
      ),
    ],
  );

  void _save(BuildContext context) {
    final value = int.tryParse(_minutes.text.trim());
    if (value == null || value < 1 || value > 180) {
      showAppMessage(
        context,
        'Choose a duration from 1 to 180 minutes.',
        isError: true,
      );
      return;
    }
    Navigator.pop(context, value);
  }
}

class _QuickAddDialog extends StatefulWidget {
  const _QuickAddDialog({required this.client, required this.onDataChanged});

  final BackendClient client;
  final VoidCallback onDataChanged;

  @override
  State<_QuickAddDialog> createState() => _QuickAddDialogState();
}

class _QuickAddDialogState extends State<_QuickAddDialog> {
  final _titleController = TextEditingController();
  bool _saving = false;

  Future<void> _save(String type) async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;

    setState(() => _saving = true);
    try {
      if (type == 'task') {
        await widget.client.create('tasks', {
          'title': title,
          'status': 'pending',
        });
      } else if (type == 'goal') {
        await widget.client.create('goals', {
          'title': title,
          'period': 'weekly',
        });
      } else if (type == 'health') {
        await widget.client.create('health-logs', {
          'logged_at': DateTime.now().toUtc().toIso8601String(),
          'metric': title,
        });
      } else if (type == 'medicine') {
        final now = DateTime.now().toUtc().toIso8601String();
        await widget.client.create('medicine', {
          'medicine_name': title,
          'status': 'taken',
          'scheduled_at': now,
          'taken_at': now,
        });
      }
      widget.onDataChanged();
      if (mounted) {
        Navigator.pop(context);
        showAppMessage(context, 'Added successfully.');
      }
    } catch (e) {
      if (mounted) {
        showAppMessage(context, '$e', isError: true);
        setState(() => _saving = false);
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_saving) {
      return const AlertDialog(
        content: SizedBox(
          width: 300,
          height: 100,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return AlertDialog(
      title: const Text('Quick add'),
      content: SizedBox(
        width: 380,
        child: TextField(
          controller: _titleController,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Task, goal, health detail, or medicine',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _save('task'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => _save('health'),
          icon: const Icon(Icons.favorite_rounded),
          label: const Text('Health'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => _save('medicine'),
          icon: const Icon(Icons.medication_rounded),
          label: const Text('Medicine'),
        ),
        FilledButton.icon(
          onPressed: () => _save('goal'),
          icon: const Icon(Icons.track_changes_rounded),
          label: const Text('Goal'),
        ),
        FilledButton.icon(
          onPressed: () => _save('task'),
          icon: const Icon(Icons.check_circle_outline_rounded),
          label: const Text('Task'),
        ),
      ],
    );
  }
}

class _PanelHeading extends StatelessWidget {
  const _PanelHeading({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.action,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: appPurple, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: appMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        ?action,
      ],
    );
  }
}

class _SnapshotMetric extends StatelessWidget {
  const _SnapshotMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: appPanelLight,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: appMuted, fontSize: 10),
          ),
        ],
      ),
    ),
  );
}

class _TaskCountChip extends StatelessWidget {
  const _TaskCountChip({
    required this.label,
    required this.count,
    required this.color,
  });
  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Chip(
    visualDensity: VisualDensity.compact,
    avatar: Icon(Icons.circle, size: 9, color: color),
    label: Text('$label $count', style: const TextStyle(fontSize: 11)),
    side: BorderSide(color: color.withValues(alpha: .35)),
  );
}

class _DashboardRow extends StatelessWidget {
  const _DashboardRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: appBorder)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: appMuted)),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardMetricCard extends StatelessWidget {
  const _DashboardMetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: appPanel,
        borderRadius: BorderRadius.circular(appRadius),
        border: Border.all(color: appBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: appMuted, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveClock extends StatefulWidget {
  const _LiveClock();

  @override
  State<_LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<_LiveClock> {
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          const Icon(Icons.access_time_rounded, size: 17, color: appCyan),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _formatCurrentTime(_now),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: appMuted),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatCurrentTime(DateTime dateTime) {
  final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
  final minute = dateTime.minute.toString().padLeft(2, '0');
  final second = dateTime.second.toString().padLeft(2, '0');
  final period = dateTime.hour < 12 ? 'AM' : 'PM';
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${weekdays[dateTime.weekday - 1]}, ${months[dateTime.month - 1]} '
      '${dateTime.day} · $hour:$minute:$second $period';
}
