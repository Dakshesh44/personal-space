import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';

class GoalsPage extends StatefulWidget {
  const GoalsPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;

  @override
  State<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<GoalsPage> {
  late Future<List<List<Map<String, dynamic>>>> _data;

  @override
  void initState() {
    super.initState();
    _data = _loadData();
    widget.dataRevision.addListener(_onDataChanged);
  }

  @override
  void didUpdateWidget(covariant GoalsPage oldWidget) {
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

  void _onDataChanged() => _refresh();
  void _refresh() {
    setState(() {
      _data = _loadData();
    });
  }

  Future<List<List<Map<String, dynamic>>>> _loadData() =>
      Future.wait([widget.client.list('goals'), widget.client.list('habits')]);

  Future<void> _createGoal() async {
    final goal = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _GoalDialog(),
    );
    if (goal == null) return;
    try {
      await widget.client.create('goals', goal);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Goal created.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _createHabit() async {
    final habit = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _HabitDialog(),
    );
    if (habit == null) return;
    try {
      await widget.client.create('habits', habit);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Habit created.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> goal, String status) async {
    try {
      await widget.client.update('goals', '${goal['id']}', {'status': status});
      widget.onDataChanged();
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _editGoal(Map<String, dynamic> goal) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _GoalDialog(goal: goal),
    );
    if (values == null) return;
    try {
      await widget.client.update('goals', '${goal['id']}', values);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Goal updated.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _deleteGoal(Map<String, dynamic> goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete goal?'),
        content: Text(
          '“${goal['title']}” and its goal progress will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client.delete('goals', '${goal['id']}');
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Goal deleted.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<List<Map<String, dynamic>>>>(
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

        final goals = snapshot.data![0];
        final habits = snapshot.data![1];

        final activeGoals = goals
            .where((goal) => goal['status'] == 'active')
            .toList();
        final pausedOrDoneGoals = goals
            .where((goal) => goal['status'] != 'active')
            .toList();
        final activeHabits = habits
            .where(
              (habit) =>
                  habit['active'] == true ||
                  habit['active'] == 1 ||
                  habit['active'] == '1',
            )
            .toList();

        return PageBody(
          padding: kPagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                child: Wrap(
                  spacing: 24,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _GoalOverviewMetric(
                      label: 'Active goals',
                      value: '${activeGoals.length}',
                      icon: Icons.track_changes_rounded,
                      color: appCyan,
                    ),
                    _GoalOverviewMetric(
                      label: 'Daily habits',
                      value: '${activeHabits.length}',
                      icon: Icons.repeat_rounded,
                      color: appPurple,
                    ),
                    _GoalOverviewMetric(
                      label: 'Completed goals',
                      value:
                          '${goals.where((goal) => goal['status'] == 'completed').length}',
                      icon: Icons.check_circle_outline_rounded,
                      color: appGreen,
                    ),
                    const Text(
                      'Build momentum one check-in at a time.',
                      style: TextStyle(color: appMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isDesktop = constraints.maxWidth >= 900;

                  final habitsSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHeader(
                        title: 'Habits',
                        subtitle:
                            'Your repeatable routines and recent consistency.',
                        action: FilledButton.tonalIcon(
                          onPressed: _createHabit,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add habit'),
                        ),
                      ),
                      if (activeHabits.isEmpty)
                        const Panel(
                          child: EmptyState(
                            icon: Icons.repeat_rounded,
                            title: 'No habits',
                            message: 'Build a streak.',
                          ),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final count = activeHabits.length;
                            final desiredColumns = count <= 1
                                ? 1
                                : count <= 4
                                ? 2
                                : 3;
                            final columns = desiredColumns
                                .clamp(
                                  1,
                                  (constraints.maxWidth / 250).floor().clamp(
                                    1,
                                    3,
                                  ),
                                )
                                .toInt();
                            return GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: 8,
                                    mainAxisSpacing: 8,
                                    mainAxisExtent: 180,
                                  ),
                              itemCount: count,
                              itemBuilder: (context, index) {
                                final habit = activeHabits[index];
                                return _HabitCard(
                                  key: ValueKey(
                                    '${habit['id']}:${widget.dataRevision.value}',
                                  ),
                                  client: widget.client,
                                  habit: habit,
                                  onDataChanged: widget.onDataChanged,
                                );
                              },
                            );
                          },
                        ),
                    ],
                  );

                  final goalsSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHeader(
                        title: 'Goals',
                        subtitle: 'Long-term targets with progress, streaks, and notes.',
                        action: FilledButton.icon(
                          onPressed: _createGoal,
                          icon: const Icon(Icons.add),
                          label: const Text('New goal'),
                        ),
                      ),
                      if (goals.isEmpty)
                        const Panel(
                          child: EmptyState(
                            icon: Icons.track_changes_rounded,
                            title: 'No goals',
                            message: 'Create a focus for the month.',
                          ),
                        )
                      else ...[
                        if (activeGoals.isNotEmpty)
                          for (final goal in activeGoals)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _GoalCard(
                                key: ValueKey(
                                  '${goal['id']}:${widget.dataRevision.value}',
                                ),
                                client: widget.client,
                                goal: goal,
                                onDataChanged: widget.onDataChanged,
                                onComplete: () => _setStatus(goal, 'completed'),
                                onPause: () => _setStatus(goal, 'paused'),
                                onEdit: () => _editGoal(goal),
                                onDelete: () => _deleteGoal(goal),
                              ),
                            ),
                        if (pausedOrDoneGoals.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          const Text('Past and paused goals'),
                          const SizedBox(height: 8),
                          for (final goal in pausedOrDoneGoals)
                            Container(
                              margin: const EdgeInsets.only(bottom: 4),
                              child: ListTile(
                                visualDensity: VisualDensity.compact,
                                tileColor: appPanel,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    appRadiusSm,
                                  ),
                                ),
                                leading: Icon(
                                  goal['status'] == 'completed'
                                      ? Icons.check_circle
                                      : Icons.pause_circle_outline,
                                  color: goal['status'] == 'completed'
                                      ? appGreen
                                      : appMuted,
                                  size: 18,
                                ),
                                title: Text(
                                  goal['title']?.toString() ?? 'Untitled goal',
                                  style: const TextStyle(fontSize: 13),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (goal['status'] == 'paused')
                                      TextButton(
                                        onPressed: () =>
                                            _setStatus(goal, 'active'),
                                        child: const Text(
                                          'Resume',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    PopupMenuButton<String>(
                                      padding: EdgeInsets.zero,
                                      iconSize: 18,
                                      onSelected: (value) {
                                        if (value == 'edit') _editGoal(goal);
                                        if (value == 'delete') {
                                          _deleteGoal(goal);
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('Edit'),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ],
                    ],
                  );

                  if (isDesktop) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: goalsSection),
                        const SizedBox(width: 16),
                        Expanded(child: habitsSection),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      goalsSection,
                      const SizedBox(height: 32),
                      habitsSection,
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GoalOverviewMetric extends StatelessWidget {
  const _GoalOverviewMetric({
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
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: 18),
      const SizedBox(width: 7),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(color: appMuted)),
    ],
  );
}

class _HabitCard extends StatefulWidget {
  const _HabitCard({
    required this.client,
    required this.habit,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final Map<String, dynamic> habit;
  final VoidCallback onDataChanged;

  @override
  State<_HabitCard> createState() => _HabitCardState();
}

class _HabitCardState extends State<_HabitCard> {
  late Future<Map<String, dynamic>> _streakTracker;
  late Future<List<Map<String, dynamic>>> _weeklyLogs;
  bool _logging = false;

  @override
  void initState() {
    super.initState();
    _streakTracker = widget.client.habitStreak('${widget.habit['id']}');
    _weeklyLogs = _loadWeeklyLogs();
  }

  Future<List<Map<String, dynamic>>> _loadWeeklyLogs() =>
      widget.client.list('habits/${widget.habit['id']}/logs');

  Future<void> _markHabit(bool achieved) async {
    String? note;
    if (!achieved) {
      note = await _failureReason(context, 'Why was this habit missed?');
      if (note == null) return;
      note = '__FAILED__: $note';
    }
    if (_logging) return;
    setState(() => _logging = true);
    try {
      await widget.client.logHabit('${widget.habit['id']}', note: note);
      widget.onDataChanged();
      if (mounted) {
        showAppMessage(
          context,
          achieved ? 'Habit marked achieved.' : 'Miss recorded.',
        );
      }
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _logging = false;
          _streakTracker = widget.client.habitStreak('${widget.habit['id']}');
          _weeklyLogs = _loadWeeklyLogs();
        });
      }
    }
  }

  Future<void> _showHabitDetails() async {
    try {
      final logs = await widget.client.habitLogs('${widget.habit['id']}');
      if (!mounted) return;
      final created = DateTime.tryParse('${widget.habit['created_at'] ?? ''}')
          ?.toLocal();
      final first =
          created ??
          (logs.isEmpty
              ? DateTime.now()
              : DateTime.tryParse('${logs.last['completed_at']}')?.toLocal() ??
                    DateTime.now());
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${widget.habit['name']} — history'),
          content: SizedBox(
            width: 520,
            height: 440,
            child: ListView(
              children: [
                Text(
                  'Tracking from ${formatDate(first.toIso8601String())} to ${formatDate(DateTime.now().toIso8601String())}',
                ),
                const SizedBox(height: 12),
                if (logs.isEmpty) const Text('No daily logs yet.'),
                for (final log in logs) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      '${log['note'] ?? ''}'.startsWith('__FAILED__:')
                          ? Icons.cancel_outlined
                          : Icons.check_circle_outline,
                      color: '${log['note'] ?? ''}'.startsWith('__FAILED__:')
                          ? appRed
                          : appGreen,
                    ),
                    title: Text(
                      '${log['note'] ?? ''}'.startsWith('__FAILED__:')
                          ? 'Failed'
                          : 'Achieved',
                    ),
                    subtitle: Text(
                      '${formatDate(log['completed_at'])}${'${log['note'] ?? ''}'.startsWith('__FAILED__:') ? ' · ${'${log['note']}'.replaceFirst('__FAILED__:', '').trim()}' : ''}',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _editHabit() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _HabitDialog(habit: widget.habit),
    );
    if (values == null) return;
    try {
      await widget.client.update('habits', '${widget.habit['id']}', values);
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _deleteHabit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete habit?'),
        content: Text(
          '“${widget.habit['name']}” and its logs will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client.delete('habits', '${widget.habit['id']}');
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final habit = widget.habit;
    final cadence = habit['cadence']?.toString() ?? 'daily';

    return Panel(
      padding: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.repeat_rounded, color: appPurple),
              const SizedBox(width: 9),
              Text(
                cadence.toUpperCase(),
                style: const TextStyle(color: appMuted),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _showHabitDetails,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.history, size: 16),
                label: const Text('History'),
              ),
              PopupMenuButton<String>(
                tooltip: 'Habit options',
                onSelected: (val) {
                  if (val == 'edit') _editHabit();
                  if (val == 'archive') {
                    widget.client
                        .update('habits', '${habit['id']}', {'active': false})
                        .then((_) => widget.onDataChanged());
                  }
                  if (val == 'delete') _deleteHabit();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit habit')),
                  PopupMenuItem(value: 'archive', child: Text('Archive habit')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete completely'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            habit['name']?.toString() ?? 'Untitled habit',
            style: Theme.of(context).textTheme.titleMedium,
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          FutureBuilder<Map<String, dynamic>>(
            future: _streakTracker,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const LinearProgressIndicator(minHeight: 2);
              }
              if (snapshot.hasError) {
                return Text(
                  'Stats unavailable',
                  style: const TextStyle(color: Colors.orangeAccent),
                );
              }
              final data = snapshot.data!;
              return Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_fire_department,
                        color: Colors.orangeAccent,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text('${data['current_streak'] ?? 0} streak'),
                    ],
                  ),
                  Text(
                    'Best: ${data['longest_streak'] ?? 0}',
                    style: const TextStyle(color: appMuted),
                  ),
                ],
              );
            },
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _weeklyLogs,
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();
              final today = DateUtils.dateOnly(DateTime.now());
              final markedToday = snapshot.data!.any((log) {
                final date = DateTime.tryParse('${log['completed_at'] ?? ''}')
                    ?.toLocal();
                return date != null && DateUtils.isSameDay(date, today);
              });
              if (markedToday) return const SizedBox.shrink();
              return Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _logging ? null : () => _markHabit(true),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: const Text('Achieved'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _logging ? null : () => _markHabit(false),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Failed'),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HabitDialog extends StatefulWidget {
  const _HabitDialog({this.habit});
  final Map<String, dynamic>? habit;

  @override
  State<_HabitDialog> createState() => _HabitDialogState();
}

class _HabitDialogState extends State<_HabitDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  String _cadence = 'daily';

  @override
  void initState() {
    super.initState();
    if (widget.habit != null) {
      _name.text = widget.habit!['name']?.toString() ?? '';
      _cadence = widget.habit!['cadence']?.toString() ?? 'daily';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.habit == null ? 'Create habit' : 'Edit habit'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Habit name',
                  hintText: 'e.g., Read 10 pages',
                ),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _cadence,
                decoration: const InputDecoration(labelText: 'Frequency'),
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'weekdays', child: Text('Weekdays')),
                  DropdownMenuItem(value: 'weekends', child: Text('Weekends')),
                ],
                onChanged: (val) => setState(() => _cadence = val ?? 'daily'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'cadence': _cadence,
              'active': true,
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _GoalCard extends StatefulWidget {
  const _GoalCard({
    required this.client,
    required this.goal,
    required this.onDataChanged,
    required this.onComplete,
    required this.onPause,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });

  final BackendClient client;
  final Map<String, dynamic> goal;
  final VoidCallback onDataChanged;
  final VoidCallback onComplete;
  final VoidCallback onPause;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<_GoalCard> {
  late Future<Map<String, dynamic>> _progress;
  bool _savingCheckIn = false;

  @override
  void initState() {
    super.initState();
    _progress = widget.client.goalProgress(
      '${widget.goal['id']}',
      today: DateTime.now(),
    );
  }

  Future<void> _recordActivity() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => const _GoalActivityDialog(),
    );
    if (result == null) return;
    try {
      await widget.client.recordGoalActivity(
        '${widget.goal['id']}',
        activity: result['activity'] as String,
        occurredAt: result['occurred_at'] as DateTime,
        durationMinutes: result['duration_minutes'] as int,
        category: result['category'] as String,
      );
      widget.onDataChanged();
      if (mounted) {
        setState(() {
          _progress = widget.client.goalProgress(
            '${widget.goal['id']}',
            today: DateTime.now(),
          );
        });
        showAppMessage(context, 'Goal activity recorded.');
      }
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _markToday({required bool alreadyCheckedIn}) async {
    if (_savingCheckIn || alreadyCheckedIn) return;
    setState(() => _savingCheckIn = true);
    final now = DateTime.now();
    final goalId = '${widget.goal['id']}';
    try {
      await widget.client.recordGoalActivity(
        goalId,
        activity: 'Daily check-in',
        occurredAt: now,
        durationMinutes: 0,
        category: 'goal_checkin',
      );
      if (!mounted) return;
      setState(() {
        _progress = widget.client.goalProgress(goalId, today: DateTime.now());
      });
      widget.onDataChanged();
      showAppMessage(context, 'Today marked complete. Your streak is saved.');
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(context, error.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _savingCheckIn = false);
    }
  }

  Future<void> _markFailedToday() async {
    final reason = await _failureReason(
      context,
      'Why was today’s goal missed?',
    );
    if (reason == null) return;
    try {
      final now = DateTime.now();
      await widget.client.recordGoalActivity(
        '${widget.goal['id']}',
        activity: reason,
        occurredAt: now,
        durationMinutes: 0,
        category: 'goal_failed',
      );
      if (!mounted) return;
      setState(() {
        _progress = widget.client.goalProgress(
          '${widget.goal['id']}',
          today: DateTime.now(),
        );
      });
      widget.onDataChanged();
      showAppMessage(context, 'Miss recorded with your reason.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _showDetails() async {
    try {
      final details = await widget.client.goalOverview('${widget.goal['id']}');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _GoalDetailsDialog(details: details),
      );
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  int _count(dynamic value) => int.tryParse('$value') ?? 0;

  @override
  Widget build(BuildContext context) {
    final goal = widget.goal;
    final period = goal['period']?.toString() ?? 'goal';
    return FutureBuilder<Map<String, dynamic>>(
      future: _progress,
      builder: (context, snapshot) => Semantics(
        button: true,
        label: 'Open full details for ${goal['title'] ?? 'goal'}',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showDetails,
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(_periodIcon(period), color: appCyan),
                      const SizedBox(width: 9),
                      Text(
                        period.toUpperCase(),
                        style: const TextStyle(color: appMuted),
                      ),
                      const Spacer(),
                      PopupMenuButton<String>(
                        tooltip: 'Goal options',
                        onSelected: (value) {
                          if (value == 'complete') widget.onComplete();
                          if (value == 'pause') widget.onPause();
                          if (value == 'edit') widget.onEdit();
                          if (value == 'delete') widget.onDelete();
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit goal'),
                          ),
                          PopupMenuItem(
                            value: 'complete',
                            child: Text('Mark complete'),
                          ),
                          PopupMenuItem(
                            value: 'pause',
                            child: Text('Pause goal'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete goal'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    goal['title']?.toString() ?? 'Untitled goal',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (goal['description'] != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      goal['description'].toString(),
                      style: const TextStyle(color: appMuted),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(
                        Icons.flag_outlined,
                        size: 16,
                        color: appMuted,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        formatDate(goal['target_date']),
                        style: const TextStyle(color: appMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.hasError)
                    Text(
                      'Progress unavailable: ${snapshot.error}',
                      style: const TextStyle(color: Colors.orangeAccent),
                    )
                  else if (!snapshot.hasData)
                    const LinearProgressIndicator(minHeight: 2)
                  else ...[
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.local_fire_department,
                              color: Colors.orangeAccent,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${snapshot.data!['current_streak']} day streak',
                            ),
                          ],
                        ),
                        Text(
                          '${snapshot.data!['activity_days']} active days',
                          style: const TextStyle(color: appMuted),
                        ),
                      ],
                    ),
                  ],
                  if (snapshot.hasError || snapshot.hasData) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _savingCheckIn || _isCheckedIn(snapshot)
                              ? null
                              : () => _markToday(
                                  alreadyCheckedIn: _isCheckedIn(snapshot),
                                ),
                          icon: Icon(
                            _isCheckedIn(snapshot)
                                ? Icons.check_circle_outline_rounded
                                : Icons.local_fire_department_rounded,
                          ),
                          label: Text(
                            _isCheckedIn(snapshot)
                                ? 'Marked today'
                                : _savingCheckIn
                                ? 'Saving…'
                                : 'Mark today done',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _markFailedToday,
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Failed'),
                        ),
                        TextButton.icon(
                          onPressed: _recordActivity,
                          icon: const Icon(Icons.add_task_rounded),
                          label: const Text('Add details'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _isCheckedIn(AsyncSnapshot<Map<String, dynamic>> snapshot) =>
      snapshot.hasData && _count(snapshot.data!['activity_count_today']) > 0;

  IconData _periodIcon(String period) {
    return switch (period) {
      'yearly' => Icons.calendar_view_month,
      'quarterly' => Icons.calendar_view_month,
      'monthly' => Icons.calendar_month,
      'weekly' => Icons.date_range,
      _ => Icons.today,
    };
  }
}

class _GoalDetailsDialog extends StatelessWidget {
  const _GoalDetailsDialog({required this.details});
  final Map<String, dynamic> details;

  @override
  Widget build(BuildContext context) {
    List<Map<String, dynamic>> records(String key) =>
        (details[key] as List? ?? [])
            .whereType<Map>()
            .map((record) => Map<String, dynamic>.from(record))
            .toList();
    final activities = records('activities');
    final checkins = records('checkins');
    final roadmaps = records('roadmaps');
    final history = records('daily_history');
    return AlertDialog(
      title: Text('${details['goal']?['title'] ?? 'Goal'} — full progress'),
      content: SizedBox(
        width: 640,
        height: 520,
        child: ListView(
          children: [
            Wrap(
              spacing: 18,
              children: [
                Chip(
                  avatar: const Icon(
                    Icons.local_fire_department,
                    color: Colors.orangeAccent,
                    size: 18,
                  ),
                  label: Text('${details['current_streak'] ?? 0} day streak'),
                ),
                Chip(
                  label: Text('Best ${details['longest_streak'] ?? 0} days'),
                ),
                Chip(
                  label: Text('${details['activity_days'] ?? 0} active days'),
                ),
                Chip(label: Text('${details['missed_days'] ?? 0} missed days')),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Goal period: ${formatDate(details['goal']?['created_at'])} → ${details['goal']?['target_date'] == null ? 'No end date set' : formatDate(details['goal']?['target_date'])}',
              style: const TextStyle(color: appMuted),
            ),
            const SizedBox(height: 14),
            Text(
              'Tracking: ${formatDate(details['goal']?['created_at'])} to ${formatDate(DateTime.now().toIso8601String())} · Last 28 days shown',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final day in history)
                  Tooltip(
                    message:
                        '${day['date']}: ${day['status'] ?? (day['recorded'] == true ? 'completed' : 'missed')}',
                    child: Icon(
                      day['status'] == 'failed'
                          ? Icons.cancel_outlined
                          : day['recorded'] == true
                          ? Icons.check_circle_rounded
                          : Icons.cancel_outlined,
                      size: 18,
                      color: day['status'] == 'failed'
                          ? appRed
                          : day['recorded'] == true
                          ? appGreen
                          : appMuted,
                    ),
                  ),
              ],
            ),
            const Divider(height: 28),
            Text('Roadmaps', style: Theme.of(context).textTheme.titleMedium),
            if (roadmaps.isEmpty)
              const Text(
                'No roadmap connected yet.',
                style: TextStyle(color: appMuted),
              ),
            for (final roadmap in roadmaps)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.account_tree_outlined,
                  color: appCyan,
                ),
                title: Text('${roadmap['title']}'),
                subtitle: Text(
                  '${roadmap['status']?['progress_percent'] ?? 0}% complete · ${roadmap['status']?['status'] ?? 'ACTIVE'}',
                ),
              ),
            const Divider(height: 28),
            Text(
              'Daily notes & activity',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (activities.isEmpty)
              const Text(
                'No activity recorded yet. Add details after a study session.',
                style: TextStyle(color: appMuted),
              ),
            for (final activity in activities)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notes_rounded, color: appPurple),
                title: Text('${activity['activity']}'),
                subtitle: Text(
                  '${activity['activity_date']} · ${activity['duration_minutes'] ?? 0} min · ${activity['category'] ?? 'goal'}',
                ),
              ),
            const Divider(height: 28),
            Text(
              'Check-ins & comments',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (checkins.isEmpty)
              const Text(
                'No check-in comments yet.',
                style: TextStyle(color: appMuted),
              ),
            for (final item in checkins)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  item['result'] == 'complete'
                      ? Icons.check_circle
                      : Icons.comment_outlined,
                  color: item['result'] == 'complete' ? appGreen : appMuted,
                ),
                title: Text(
                  '${item['date']} · ${item['result']} (${item['progress_percent'] ?? 0}%)',
                ),
                subtitle: Text(
                  '${item['note'] ?? item['reason'] ?? 'No comment'}',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

Future<String?> _failureReason(BuildContext context, String prompt) async {
  final controller = TextEditingController();
  try {
    return await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record a miss'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: prompt,
            hintText: 'Add a short reason',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(context, value);
            },
            child: const Text('Save reason'),
          ),
        ],
      ),
    );
  } finally {
    controller.dispose();
  }
}

class _GoalActivityDialog extends StatefulWidget {
  const _GoalActivityDialog();

  @override
  State<_GoalActivityDialog> createState() => _GoalActivityDialogState();
}

class _GoalActivityDialogState extends State<_GoalActivityDialog> {
  final _activity = TextEditingController();
  final _duration = TextEditingController(text: '0');
  final _category = TextEditingController(text: 'goal');

  @override
  void dispose() {
    _activity.dispose();
    _duration.dispose();
    _category.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record goal activity'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _activity,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'What did you do?',
                hintText: 'Read two chapters, practiced for 30 minutes…',
              ),
              minLines: 2,
              maxLines: 4,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _duration,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Minutes spent'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _category,
              decoration: const InputDecoration(labelText: 'Activity category'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final activity = _activity.text.trim();
            final minutes = int.tryParse(_duration.text.trim());
            if (activity.isEmpty || minutes == null || minutes < 0) {
              showAppMessage(
                context,
                'Enter activity details and valid minutes.',
                isError: true,
              );
              return;
            }
            Navigator.pop(context, {
              'activity': activity,
              'duration_minutes': minutes,
              'category': _category.text.trim().isEmpty
                  ? 'goal'
                  : _category.text.trim(),
              'occurred_at': DateTime.now(),
            });
          },
          child: const Text('Record'),
        ),
      ],
    );
  }
}

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({this.goal});

  final Map<String, dynamic>? goal;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _targetDate = TextEditingController();
  String _period = 'weekly';

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    if (goal == null) return;
    _title.text = goal['title']?.toString() ?? '';
    _description.text = goal['description']?.toString() ?? '';
    _targetDate.text = goal['target_date']?.toString() ?? '';
    _period = goal['period']?.toString() ?? 'weekly';
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _targetDate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.goal == null ? 'Create a goal' : 'Edit goal'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Goal'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a goal'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _period,
                decoration: const InputDecoration(labelText: 'Timeframe'),
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                  DropdownMenuItem(value: 'quarterly', child: Text('3 months')),
                  DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                ],
                onChanged: (value) =>
                    setState(() => _period = value ?? 'weekly'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _targetDate,
                decoration: const InputDecoration(
                  labelText: 'Target date (optional)',
                  hintText: 'YYYY-MM-DD',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
                minLines: 2,
                maxLines: 4,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final targetDate = _targetDate.text.trim();
            if (targetDate.isNotEmpty &&
                DateTime.tryParse(targetDate) == null) {
              showAppMessage(
                context,
                'Enter a valid date using YYYY-MM-DD.',
                isError: true,
              );
              return;
            }
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'period': _period,
              'target_date': targetDate.isEmpty ? null : targetDate,
              'description': _description.text.trim().isEmpty
                  ? null
                  : _description.text.trim(),
            });
          },
          child: Text(widget.goal == null ? 'Create goal' : 'Save goal'),
        ),
      ],
    );
  }
}
