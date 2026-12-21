import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';
import 'credential_store.dart';

String _twoDigits(int value) => value.toString().padLeft(2, '0');

class _TimelineData {
  const _TimelineData({
    required this.events,
    required this.routines,
    required this.deadlines,
    required this.reminders,
    required this.exams,
    required this.goals,
  });

  final List<Map<String, dynamic>> events;
  final List<Map<String, dynamic>> routines; // Habits
  final List<Map<String, dynamic>> deadlines; // Tasks with due_at
  final List<Map<String, dynamic>> reminders;
  final List<Map<String, dynamic>> exams;
  final List<Map<String, dynamic>> goals;
}

class SchedulePage extends StatefulWidget {
  const SchedulePage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    required this.selectedDate,
    required this.detailsRequest,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;
  final ValueNotifier<DateTime> selectedDate;
  final ValueListenable<int> detailsRequest;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  late Future<_TimelineData> _data;
  DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());
  String _viewMode = 'month';
  bool _showDayDetails = false;
  bool _dayDetailsDialogOpen = false;
  final CredentialStore _windows = CredentialStore();

  @override
  void initState() {
    super.initState();
    _data = _loadData();
    widget.dataRevision.addListener(_onDataChanged);
    _selectedDate = DateUtils.dateOnly(widget.selectedDate.value);
    widget.selectedDate.addListener(_onSelectedDateChanged);
    widget.detailsRequest.addListener(_onDetailsRequested);
  }

  @override
  void didUpdateWidget(covariant SchedulePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataRevision != widget.dataRevision) {
      oldWidget.dataRevision.removeListener(_onDataChanged);
      widget.dataRevision.addListener(_onDataChanged);
      _refresh();
    }
    if (oldWidget.selectedDate != widget.selectedDate) {
      oldWidget.selectedDate.removeListener(_onSelectedDateChanged);
      widget.selectedDate.addListener(_onSelectedDateChanged);
      _selectedDate = DateUtils.dateOnly(widget.selectedDate.value);
    }
    if (oldWidget.detailsRequest != widget.detailsRequest) {
      oldWidget.detailsRequest.removeListener(_onDetailsRequested);
      widget.detailsRequest.addListener(_onDetailsRequested);
    }
  }

  @override
  void dispose() {
    widget.dataRevision.removeListener(_onDataChanged);
    widget.selectedDate.removeListener(_onSelectedDateChanged);
    widget.detailsRequest.removeListener(_onDetailsRequested);
    super.dispose();
  }

  void _onDataChanged() => _refresh();
  void _onSelectedDateChanged() {
    if (!mounted) return;
    setState(() {
      _selectedDate = DateUtils.dateOnly(widget.selectedDate.value);
      _showDayDetails = true;
    });
  }

  void _onDetailsRequested() {
    if (mounted) setState(() => _showDayDetails = true);
  }

  void _selectDate(DateTime date) {
    if (mounted) {
      setState(() {
        _selectedDate = DateUtils.dateOnly(date);
        _showDayDetails = true;
      });
    }
    widget.selectedDate.value = DateUtils.dateOnly(date);
  }

  void _openDayDetailsPopup({
    required List<Map<String, dynamic>> events,
    required List<Map<String, dynamic>> deadlines,
    required List<Map<String, dynamic>> exams,
    required List<Map<String, dynamic>> goals,
  }) {
    if (!_showDayDetails || _dayDetailsDialogOpen) return;
    _showDayDetails = false;
    _dayDetailsDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _dayDetailsDialogOpen = false;
        return;
      }
      showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.82,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _buildDayAgenda(events, deadlines, exams, goals),
            ),
          ),
        ),
      ).whenComplete(() {
        if (mounted) setState(() => _dayDetailsDialogOpen = false);
      });
    });
  }

  void _refresh() {
    setState(() {
      _data = _loadData();
    });
  }

  bool _isSameDay(dynamic value, DateTime day) {
    final parsed = DateTime.tryParse('${value ?? ''}')?.toLocal();
    return parsed != null &&
        parsed.year == day.year &&
        parsed.month == day.month &&
        parsed.day == day.day;
  }

  DateTime _weekStart(DateTime date) =>
      DateUtils.dateOnly(date.subtract(Duration(days: date.weekday - 1)));

  Widget _weekPicker() {
    final start = _weekStart(_selectedDate);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous week',
            onPressed: () =>
                _selectDate(_selectedDate.subtract(const Duration(days: 7))),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Text(
                          '${['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i]}\n${start.add(Duration(days: i)).day}',
                        ),
                        selected: DateUtils.isSameDay(
                          _selectedDate,
                          start.add(Duration(days: i)),
                        ),
                        onSelected: (_) =>
                            _selectDate(start.add(Duration(days: i))),
                        labelStyle: TextStyle(
                          color:
                              DateUtils.isSameDay(
                                _selectedDate,
                                start.add(Duration(days: i)),
                              )
                              ? appBackground
                              : appMuted,
                          fontSize: 12,
                        ),
                        showCheckmark: false,
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Choose date',
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null && mounted) _selectDate(picked);
            },
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton(
            tooltip: 'Next week',
            onPressed: () =>
                _selectDate(_selectedDate.add(const Duration(days: 7))),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  Widget _monthPicker() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: () => _selectDate(
              DateTime(_selectedDate.year, _selectedDate.month - 1, 1),
            ),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              _monthLabel(_selectedDate),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          TextButton(
            onPressed: () {
              final today = DateUtils.dateOnly(DateTime.now());
              _selectDate(today);
            },
            child: const Text('Today'),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: () => _selectDate(
              DateTime(_selectedDate.year, _selectedDate.month + 1, 1),
            ),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          IconButton(
            tooltip: 'Choose date',
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null && mounted) _selectDate(picked);
            },
            icon: const Icon(Icons.calendar_month_outlined),
          ),
        ],
      ),
    );
  }

  String _monthLabel(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  bool _eventOccursOn(Map<String, dynamic> event, DateTime day) {
    final start = DateTime.tryParse('${event['start_at'] ?? ''}')?.toLocal();
    if (start == null ||
        DateUtils.dateOnly(day).isBefore(DateUtils.dateOnly(start))) {
      return false;
    }
    if (event['recurrence'] != 'weekly') return DateUtils.isSameDay(start, day);
    if (start.weekday != day.weekday) return false;
    final end = DateTime.tryParse('${event['recurrence_end'] ?? ''}')
        ?.toLocal();
    return end == null ||
        !DateUtils.dateOnly(day).isAfter(DateUtils.dateOnly(end));
  }

  Widget _monthGrid(_TimelineData data) {
    final first = DateTime(_selectedDate.year, _selectedDate.month, 1);
    final gridStart = first.subtract(Duration(days: first.weekday - 1));
    return Column(
      children: [
        Row(
          children: [
            for (final day in const [
              'Mon',
              'Tue',
              'Wed',
              'Thu',
              'Fri',
              'Sat',
              'Sun',
            ])
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      day,
                      style: const TextStyle(color: appMuted, fontSize: 12),
                    ),
                  ),
                ),
              ),
          ],
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 42,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 82,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
          ),
          itemBuilder: (context, index) {
            final day = gridStart.add(Duration(days: index));
            final eventCount = data.events
                .where((event) => _eventOccursOn(event, day))
                .length;
            final dueCount = data.deadlines
                .where((task) => _isSameDay(task['due_at'], day))
                .length;
            final examCount = data.exams
                .where((exam) => _isSameDay(exam['date'], day))
                .length;
            final goalCount = data.goals
                .where((goal) => _isSameDay(goal['target_date'], day))
                .length;
            final total = eventCount + dueCount + examCount + goalCount;
            final selected = DateUtils.isSameDay(day, _selectedDate);
            final inMonth = day.month == _selectedDate.month;
            final today = DateUtils.isSameDay(day, DateTime.now());
            final activityLabels = <Widget>[
              if (eventCount > 0) _dayCountLabel(eventCount, 'event', appCyan),
              if (dueCount > 0) _dayCountLabel(dueCount, 'task', appRed),
              if (examCount > 0) _dayCountLabel(examCount, 'exam', appCoral),
              if (goalCount > 0) _dayCountLabel(goalCount, 'goal', appGreen),
            ];
            return Material(
              color: selected ? appPurple.withValues(alpha: 0.18) : appPanel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: selected
                      ? appPurple
                      : today
                      ? appCyan
                      : appBorder,
                  width: selected || today ? 1.4 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _selectDate(day),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${day.day}',
                        style: TextStyle(
                          color: inMonth
                              ? appText
                              : appMuted.withValues(alpha: 0.55),
                          fontWeight: selected || today
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      if (total > 0)
                        Wrap(
                          spacing: 5,
                          runSpacing: 2,
                          children: [
                            ...activityLabels.take(2),
                            if (activityLabels.length > 2)
                              Text(
                                '+${activityLabels.length - 2}',
                                style: const TextStyle(
                                  color: appMuted,
                                  fontSize: 10,
                                ),
                              ),
                          ],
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

  Widget _dayCountLabel(int count, String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 6, color: color),
      const SizedBox(width: 3),
      Text(
        '$count $label${count == 1 ? '' : 's'}',
        style: const TextStyle(color: appMuted, fontSize: 10),
      ),
    ],
  );

  bool _reminderOccursOn(Map<String, dynamic> reminder, DateTime day) {
    if (reminder['enabled'] != true) return false;
    final start = DateTime.tryParse('${reminder['remind_at'] ?? ''}')
        ?.toLocal();
    if (start == null ||
        DateUtils.dateOnly(day).isBefore(DateUtils.dateOnly(start))) {
      return false;
    }
    final recurrence = reminder['recurrence'];
    if (recurrence == 'daily') return true;
    if (recurrence == 'weekly') return start.weekday == day.weekday;
    return DateUtils.isSameDay(start, day);
  }

  Future<_TimelineData> _loadData() async {
    final results = await Future.wait([
      widget.client.list('events'),
      widget.client.list('plans'),
      widget.client.list('habits'),
      widget.client.list('tasks'),
      widget.client.list('health-logs'),
      widget.client.list('medicine'),
      widget.client.list('reminders'),
      widget.client.list('exams'),
      widget.client.list('goals'),
    ]);

    final rawEvents = [
      ...results[0].map((event) => {...event, 'type': 'event'}),
      ...results[1].map(
        (plan) => {
          ...plan,
          'type': 'plan',
          'start_at': plan['planned_start'],
          'duration_minutes': plan['planned_minutes'],
        },
      ),
      ...results[4].map(
        (h) => {
          ...h,
          'type': 'health',
          'title': '${h['metric']} (${h['value']} ${h['unit']})',
          'start_at': h['logged_at'],
          'category': 'health',
          'status': 'logged',
        },
      ),
      ...results[5].map(
        (m) => {
          ...m,
          'type': 'medicine',
          'title': m['medicine_name'],
          'start_at': m['taken_at'] ?? m['scheduled_at'],
          'category': 'medicine',
          'status': m['status'],
        },
      ),
    ];

    // Sort events
    rawEvents.sort(
      (a, b) => '${a['start_at'] ?? ''}'.compareTo('${b['start_at'] ?? ''}'),
    );

    final tasks = results[3];
    final deadlines = tasks
        .where((t) => t['due_at'] != null && t['status'] != 'completed')
        .toList();
    deadlines.sort((a, b) => '${a['due_at']}'.compareTo('${b['due_at']}'));

    return _TimelineData(
      events: rawEvents,
      routines: results[2].where((h) => h['active'] == true).toList(),
      deadlines: deadlines,
      reminders: results[6],
      exams: results[7],
      goals: results[8],
    );
  }

  Future<void> _createEvent() async {
    final event = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _EventDialog(initialDate: _selectedDate),
    );
    if (event == null) return;
    try {
      await widget.client.create('events', event);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Event added to your timeline.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _editEvent(Map<String, dynamic> event) async {
    final updated = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) =>
          _EventDialog(initialDate: _selectedDate, initialEvent: event),
    );
    if (updated == null) return;
    try {
      await widget.client.update('events', '${event['id']}', updated);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Event updated.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _createTask() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CalendarTaskDialog(initialDate: _selectedDate),
    );
    if (values == null) return;
    try {
      await widget.client.create('tasks', {
        ...values,
        'status': 'pending',
        'priority': 'normal',
      });
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Task added to this date.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _editTask(Map<String, dynamic> task) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) =>
          _CalendarTaskDialog(initialDate: _selectedDate, task: task),
    );
    if (values == null) return;
    try {
      await widget.client.update('tasks', '${task['id']}', values);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Task updated.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _deleteReminder(Map<String, dynamic> reminder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this reminder?'),
        content: Text('“${reminder['title'] ?? 'Reminder'}” will be removed.'),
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
    final id = '${reminder['id']}';
    try {
      try {
        await _windows.cancelReminder(id);
      } on Exception {
        // The record should still be removed if the Windows alarm is already gone.
      }
      await widget.client.delete('reminders', id);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Reminder deleted.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _editReminder(Map<String, dynamic> reminder) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ReminderDialog(
        initialDate: _selectedDate,
        initialReminder: reminder,
      ),
    );
    if (values == null) return;
    final id = '${reminder['id']}';
    try {
      final updated = await widget.client.update('reminders', id, values);
      if (updated['enabled'] == true) {
        await _scheduleWindowsAlarm(updated);
      } else {
        await _windows.cancelReminder(id);
      }
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Reminder updated.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _createReminder() async {
    final reminder = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ReminderDialog(initialDate: _selectedDate),
    );
    if (reminder == null) return;
    try {
      final saved = await widget.client.create('reminders', reminder);
      widget.onDataChanged();
      try {
        await _scheduleWindowsAlarm(saved);
      } on Exception catch (error) {
        if (mounted) {
          showAppMessage(
            context,
            'Reminder saved, but Windows could not set its background alarm: $error',
            isError: true,
          );
        }
        return;
      }
      if (mounted) {
        showAppMessage(
          context,
          'Reminder saved to Windows alarms. It can wake Personal Space while you are signed in.',
        );
      }
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _scheduleWindowsAlarm(Map<String, dynamic> reminder) async {
    final at = DateTime.tryParse('${reminder['remind_at'] ?? ''}')?.toLocal();
    if (at == null) return;
    await _windows.scheduleReminder(
      id: '${reminder['id']}',
      localStart: at,
      recurrence: '${reminder['recurrence'] ?? 'none'}',
      weekdayBit: 1 << (at.weekday % 7),
    );
  }

  Future<void> _createHealth() async {
    final record = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _HealthDialog(),
    );
    if (record == null) return;
    try {
      await widget.client.create('health-logs', {
        ...record,
        'logged_at': DateTime.now().toUtc().toIso8601String(),
      });
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Health log added.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _createMedicine() async {
    final record = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _MedicineDialog(),
    );
    if (record == null) return;
    try {
      await widget.client.create('medicine', record);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Medicine record added.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _deleteEvent(Map<String, dynamic> event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this event?'),
        content: Text(
          '“${event['title']}” will be removed from your timeline.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final resource = event['type'] == 'plan' ? 'plans' : 'events';
      await widget.client.delete(resource, '${event['id']}');
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Event removed.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  String _categorizeDate(String isoDate) {
    if (isoDate.isEmpty) return 'Unscheduled';
    final parsed = DateTime.tryParse(isoDate);
    if (parsed == null) return 'Unscheduled';

    final local = parsed.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);

    final diff = target.difference(today).inDays;

    if (diff < 0) return 'Past';
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff < 7) {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return 'Coming up: ${days[target.weekday - 1]}';
    }
    return 'Later this month';
  }

  Widget _buildGroupedEvents(List<Map<String, dynamic>> events) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final e in events) {
      final cat = _categorizeDate('${e['start_at'] ?? ''}');
      grouped.putIfAbsent(cat, () => []).add(e);
    }

    final order = ['Past', 'Today', 'Tomorrow'];
    final keys = grouped.keys.toList()
      ..sort((a, b) {
        final idxA = order.indexOf(a);
        final idxB = order.indexOf(b);
        if (idxA != -1 && idxB != -1) return idxA.compareTo(idxB);
        if (idxA != -1) return -1;
        if (idxB != -1) return 1;
        return a.compareTo(b);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: keys.map((key) {
        final items = grouped[key]!;
        if (items.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  key,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: appPurple, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < items.length; i++)
                  _EventRow(
                    event: items[i],
                    isLast: i == items.length - 1,
                    onDelete: () => _deleteEvent(items[i]),
                    onEdit: items[i]['type'] == 'event'
                        ? () => _editEvent(items[i])
                        : null,
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDeadlines(List<Map<String, dynamic>> deadlines) {
    if (deadlines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Upcoming Deadlines',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Colors.redAccent,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < deadlines.length; i++)
              _DeadlineRow(
                task: deadlines[i],
                isLast: i == deadlines.length - 1,
                onEdit: () => _editTask(deadlines[i]),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMilestones({
    required List<Map<String, dynamic>> exams,
    required List<Map<String, dynamic>> goals,
  }) {
    if (exams.isEmpty && goals.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Exams & goals',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final exam in exams)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.school_outlined, color: appCoral),
                title: Text(exam['title']?.toString() ?? 'Exam'),
                subtitle: Text(
                  '${exam['subject']?.toString() ?? 'Exam'} · ${formatDate(exam['date'])}',
                ),
              ),
            for (final goal in goals)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.flag_outlined, color: appGreen),
                title: Text(goal['title']?.toString() ?? 'Goal'),
                subtitle: Text(
                  'Goal target · ${formatDate(goal['target_date'])}',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayAgenda(
    List<Map<String, dynamic>> events,
    List<Map<String, dynamic>> deadlines,
    List<Map<String, dynamic>> exams,
    List<Map<String, dynamic>> goals,
  ) {
    final hasItems =
        events.isNotEmpty ||
        deadlines.isNotEmpty ||
        exams.isNotEmpty ||
        goals.isNotEmpty;
    final count =
        events.length + deadlines.length + exams.length + goals.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: 14,
          child: Row(
            children: [
              const Icon(Icons.event_note_rounded, color: appCyan),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Day details',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${_weekdayLabel(_selectedDate)}, ${_monthName(_selectedDate)} ${_selectedDate.day}, ${_selectedDate.year}',
                      style: const TextStyle(color: appMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                '$count ${count == 1 ? 'item' : 'items'}',
                style: const TextStyle(color: appMuted, fontSize: 12),
              ),
              PopupMenuButton<String>(
                tooltip: 'Add to this day',
                onSelected: (value) {
                  if (value == 'event') _createEvent();
                  if (value == 'task') _createTask();
                  if (value == 'health') _createHealth();
                  if (value == 'medicine') _createMedicine();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'event', child: Text('Event')),
                  PopupMenuItem(value: 'task', child: Text('Task')),
                  PopupMenuItem(value: 'health', child: Text('Health log')),
                  PopupMenuItem(value: 'medicine', child: Text('Medicine log')),
                ],
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
              IconButton(
                tooltip: 'Close day details',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!hasItems)
          const Panel(
            child: EmptyState(
              icon: Icons.event_available_outlined,
              title: 'Nothing planned for this day',
              message: 'Add an event or task, or log an activity for this day.',
            ),
          ),
        if (deadlines.isNotEmpty) _buildDeadlines(deadlines),
        _buildMilestones(exams: exams, goals: goals),
        if (events.isNotEmpty) _buildGroupedEvents(events),
      ],
    );
  }

  String _weekdayLabel(DateTime day) => const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ][day.weekday - 1];

  String _monthName(DateTime day) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][day.month - 1];

  Widget _buildAgenda(_TimelineData data) {
    final end = DateUtils.dateOnly(_selectedDate).add(const Duration(days: 31));
    final events = data.events.where((event) {
      final start = DateTime.tryParse('${event['start_at'] ?? ''}')?.toLocal();
      return start != null &&
          !DateUtils.dateOnly(start)
              .isBefore(DateUtils.dateOnly(_selectedDate)) &&
          DateUtils.dateOnly(start).isBefore(end);
    }).toList();
    final deadlines = data.deadlines.where((task) {
      final due = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
      return due != null &&
          !DateUtils.dateOnly(due)
              .isBefore(DateUtils.dateOnly(_selectedDate)) &&
          DateUtils.dateOnly(due).isBefore(end);
    }).toList();
    final exams = data.exams.where((exam) {
      final date = DateTime.tryParse('${exam['date'] ?? ''}')?.toLocal();
      return date != null &&
          !DateUtils.dateOnly(date)
              .isBefore(DateUtils.dateOnly(_selectedDate)) &&
          DateUtils.dateOnly(date).isBefore(end);
    }).toList();
    final goals = data.goals.where((goal) {
      final date = DateTime.tryParse('${goal['target_date'] ?? ''}')?.toLocal();
      return date != null &&
          !DateUtils.dateOnly(date)
              .isBefore(DateUtils.dateOnly(_selectedDate)) &&
          DateUtils.dateOnly(date).isBefore(end);
    }).toList();
    final reminders = data.reminders.where((reminder) {
      for (var i = 0; i < 31; i++) {
        if (_reminderOccursOn(reminder, _selectedDate.add(Duration(days: i)))) {
          return true;
        }
      }
      return false;
    }).toList();
    if (events.isEmpty &&
        deadlines.isEmpty &&
        exams.isEmpty &&
        goals.isEmpty &&
        reminders.isEmpty) {
      return const Panel(
        child: EmptyState(
          icon: Icons.event_note_outlined,
          title: 'No upcoming calendar items',
          message: 'Add an event or task to see it in your agenda.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reminders.isNotEmpty) _buildReminders(reminders),
        if (deadlines.isNotEmpty) _buildDeadlines(deadlines),
        _buildMilestones(exams: exams, goals: goals),
        if (events.isNotEmpty) _buildGroupedEvents(events),
      ],
    );
  }

  Widget _buildRoutines(List<Map<String, dynamic>> routines) {
    if (routines.isEmpty) {
      return const Panel(
        child: EmptyState(
          icon: Icons.repeat_rounded,
          title: 'No active routines',
          message: 'Activate habits in Goals to see your daily routines here.',
        ),
      );
    }
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.sync_rounded, color: appCyan, size: 20),
              const SizedBox(width: 8),
              Text(
                'Daily Routines',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: routines
                .map(
                  (r) => Chip(
                    label: Text(r['name']?.toString() ?? 'Routine'),
                    avatar: const Icon(Icons.check_circle_outline, size: 16),
                    backgroundColor: appPanel,
                    side: const BorderSide(color: appBorder),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildReminders(List<Map<String, dynamic>> reminders) {
    final sorted = [...reminders]
      ..sort((a, b) => '${a['remind_at']}'.compareTo('${b['remind_at']}'));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.alarm_rounded, color: appAmber, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Study reminders',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: _createReminder,
                  icon: const Icon(Icons.add_alarm_outlined, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Windows can open Personal Space for an alarm while you are signed in. The laptop must be powered on or able to wake.',
              style: TextStyle(color: appMuted, fontSize: 12),
            ),
            if (sorted.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'No reminders yet. Add a study session, break, class, or medicine reminder.',
                  style: TextStyle(color: appMuted),
                ),
              )
            else ...[
              const SizedBox(height: 10),
              for (final reminder in sorted)
                Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      size: 17,
                      color: reminder['enabled'] == true ? appAmber : appMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reminder['title']?.toString() ?? 'Reminder',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${formatDateTime(reminder['remind_at'])} · ${reminder['recurrence'] ?? 'once'}',
                            style: const TextStyle(
                              color: appMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: reminder['enabled'] == true,
                      onChanged: (enabled) async {
                        try {
                          final id = '${reminder['id']}';
                          final updated = await widget.client.update(
                            'reminders',
                            id,
                            {'enabled': enabled},
                          );
                          if (enabled) {
                            await _scheduleWindowsAlarm(updated);
                          } else {
                            await _windows.cancelReminder(id);
                          }
                          if (mounted) setState(() => _data = _loadData());
                        } on Exception catch (error) {
                          if (mounted) {
                            showAppMessage(
                              context,
                              error.toString(),
                              isError: true,
                            );
                          }
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'Edit reminder',
                      onPressed: () => _editReminder(reminder),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Delete reminder',
                      onPressed: () => _deleteReminder(reminder),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_TimelineData>(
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
        final selectedEvents = data.events.expand((event) {
          final start = DateTime.tryParse('${event['start_at'] ?? ''}')
              ?.toLocal();
          if (start == null) return <Map<String, dynamic>>[];
          if (event['recurrence'] != 'weekly') {
            return DateUtils.isSameDay(start, _selectedDate)
                ? [event]
                : <Map<String, dynamic>>[];
          }
          final end = DateTime.tryParse('${event['recurrence_end'] ?? ''}')
              ?.toLocal();
          final selected = _selectedDate;
          if (selected.weekday != start.weekday ||
              DateUtils.dateOnly(selected)
                  .isBefore(DateUtils.dateOnly(start)) ||
              (end != null &&
                  DateUtils.dateOnly(selected)
                      .isAfter(DateUtils.dateOnly(end)))) {
            return <Map<String, dynamic>>[];
          }
          final occurrence = DateTime(
            selected.year,
            selected.month,
            selected.day,
            start.hour,
            start.minute,
          );
          final originalEnd = DateTime.tryParse('${event['end_at'] ?? ''}')
              ?.toLocal();
          return [
            {
              ...event,
              'start_at': occurrence.toIso8601String(),
              if (originalEnd != null)
                'end_at': occurrence
                    .add(originalEnd.difference(start))
                    .toIso8601String(),
            },
          ];
        }).toList();
        final selectedDeadlines = data.deadlines
            .where((task) => _isSameDay(task['due_at'], _selectedDate))
            .toList();

        final selectedExams = data.exams
            .where((exam) => _isSameDay(exam['date'], _selectedDate))
            .toList();
        final selectedGoals = data.goals
            .where((goal) => _isSameDay(goal['target_date'], _selectedDate))
            .toList();

        _openDayDetailsPopup(
          events: selectedEvents,
          deadlines: selectedDeadlines,
          exams: selectedExams,
          goals: selectedGoals,
        );

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: PopupMenuButton<String>(
            tooltip: 'Add item',
            onSelected: (val) {
              if (val == 'event') _createEvent();
              if (val == 'reminder') _createReminder();
              if (val == 'health') _createHealth();
              if (val == 'medicine') _createMedicine();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'health',
                child: Row(
                  children: [
                    Icon(Icons.favorite_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Log Health'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'medicine',
                child: Row(
                  children: [
                    Icon(Icons.medication_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Log Medicine'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'reminder',
                child: Row(
                  children: [
                    Icon(Icons.alarm_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Study Reminder'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'event',
                child: Row(
                  children: [
                    Icon(Icons.event, size: 18),
                    SizedBox(width: 8),
                    Text('Add Event'),
                  ],
                ),
              ),
            ],
            child: const FloatingActionButton(
              onPressed: null,
              child: Icon(Icons.add),
            ),
          ),
          body: PageBody(
            padding: kPagePadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: 'Calendar',
                  subtitle:
                      'Plan events, reminders, deadlines, exams, and goals.',
                  action: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'month',
                        icon: Icon(Icons.calendar_month),
                        label: Text('Month'),
                      ),
                      ButtonSegment(
                        value: 'week',
                        icon: Icon(Icons.view_week_outlined),
                        label: Text('Week'),
                      ),
                      ButtonSegment(
                        value: 'agenda',
                        icon: Icon(Icons.view_agenda_outlined),
                        label: Text('Agenda'),
                      ),
                      ButtonSegment(
                        value: 'routines',
                        icon: Icon(Icons.repeat_rounded),
                        label: Text('Routines'),
                      ),
                    ],
                    selected: {_viewMode},
                    onSelectionChanged: (val) =>
                        setState(() => _viewMode = val.first),
                  ),
                ),

                if (_viewMode == 'month') ...[
                  _monthPicker(),
                  _monthGrid(data),
                ] else if (_viewMode == 'week') ...[
                  _weekPicker(),
                ] else if (_viewMode == 'agenda') ...[
                  _monthPicker(),
                  _buildAgenda(data),
                ] else ...[
                  _buildRoutines(data.routines),
                ],
                if (_viewMode == 'month' || _viewMode == 'week') ...[
                  const SizedBox(height: 16),
                  _buildReminders(data.reminders),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.isLast,
    required this.onDelete,
    this.onEdit,
  });

  final Map<String, dynamic> event;
  final bool isLast;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final endAt = event['end_at']?.toString();
    final endLabel = endAt == null ? '' : ' · until ${_formatTimeOnly(endAt)}';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 90,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _formatTimeOnly(event['start_at']),
                style: const TextStyle(
                  color: appMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  margin: const EdgeInsets.only(top: 19),
                  decoration: BoxDecoration(
                    color: event['type'] == 'health'
                        ? Colors.redAccent
                        : event['type'] == 'medicine'
                        ? Colors.green
                        : switch (event['category']) {
                            'lecture' => appCyan,
                            'lab' => appGreen,
                            'exam' => appRed,
                            'assignment' => appAmber,
                            'break' => appMuted,
                            _ => appPurple,
                          },
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(child: Container(width: 1, color: appBorder)),
              ],
            ),
          ),
          Expanded(
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
              title: Text(event['title']?.toString() ?? 'Untitled event'),
              subtitle: Text(
                '${event['category'] ?? 'other'}$endLabel · ${event['status'] ?? 'logged'}',
                style: const TextStyle(color: appMuted, fontSize: 12),
              ),
              trailing:
                  (event['type'] == 'health' || event['type'] == 'medicine')
                  ? Icon(
                      event['type'] == 'health'
                          ? Icons.favorite_rounded
                          : Icons.medication_rounded,
                      color: appMuted,
                      size: 18,
                    )
                  : PopupMenuButton<String>(
                      tooltip: 'Event actions',
                      onSelected: (action) {
                        if (action == 'edit') onEdit?.call();
                        if (action == 'delete') onDelete();
                      },
                      itemBuilder: (_) => [
                        if (onEdit != null)
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit event'),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete event'),
                        ),
                      ],
                      icon: const Icon(Icons.more_vert_rounded),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimeOnly(dynamic isoDate) {
    if (isoDate == null) return 'All day';
    final parsed = DateTime.tryParse(isoDate.toString());
    if (parsed == null) return 'All day';
    final local = parsed.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'am' : 'pm';
    return '$hour:$minute $period';
  }
}

class _DeadlineRow extends StatelessWidget {
  const _DeadlineRow({
    required this.task,
    required this.isLast,
    required this.onEdit,
  });

  final Map<String, dynamic> task;
  final bool isLast;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 90,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _formatDateShort(task['due_at']),
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  margin: const EdgeInsets.only(top: 19),
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    border: Border.all(color: Colors.redAccent, width: 2),
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(child: Container(width: 1, color: appBorder)),
              ],
            ),
          ),
          Expanded(
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
              title: Text(task['title']?.toString() ?? 'Untitled task'),
              subtitle: const Text(
                'Deadline',
                style: TextStyle(color: appMuted, fontSize: 12),
              ),
              trailing: IconButton(
                tooltip: 'Edit task',
                onPressed: onEdit,
                icon: const Icon(
                  Icons.edit_outlined,
                  color: appMuted,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateShort(dynamic isoDate) {
    if (isoDate == null) return '';
    final parsed = DateTime.tryParse(isoDate.toString());
    if (parsed == null) return '';
    final local = parsed.toLocal();
    return '${local.month}/${local.day}';
  }
}

class _CalendarTaskDialog extends StatefulWidget {
  const _CalendarTaskDialog({required this.initialDate, this.task});

  final DateTime initialDate;
  final Map<String, dynamic>? task;

  @override
  State<_CalendarTaskDialog> createState() => _CalendarTaskDialogState();
}

class _CalendarTaskDialogState extends State<_CalendarTaskDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  late DateTime _date;
  late String _status;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _title.text = task?['title']?.toString() ?? '';
    final due = DateTime.tryParse('${task?['due_at'] ?? ''}')?.toLocal();
    _date = DateUtils.dateOnly(due ?? widget.initialDate);
    const statuses = {'pending', 'in_progress', 'completed', 'cancelled'};
    final savedStatus = task?['status']?.toString() ?? 'pending';
    _status = statuses.contains(savedStatus) ? savedStatus : 'pending';
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.task == null ? 'Add task to this day' : 'Edit task'),
    content: SizedBox(
      width: 380,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _title,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Task title'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a task title'
                  : null,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null && mounted) {
                  setState(() => _date = DateUtils.dateOnly(picked));
                }
              },
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('${_date.day}/${_date.month}/${_date.year}'),
            ),
            if (widget.task != null) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'pending', child: Text('To do')),
                  DropdownMenuItem(
                    value: 'in_progress',
                    child: Text('In progress'),
                  ),
                  DropdownMenuItem(
                    value: 'completed',
                    child: Text('Completed'),
                  ),
                  DropdownMenuItem(
                    value: 'cancelled',
                    child: Text('Cancelled'),
                  ),
                ],
                onChanged: (value) =>
                    setState(() => _status = value ?? 'pending'),
              ),
            ],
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
          final dueAt = DateTime(_date.year, _date.month, _date.day, 23, 59);
          Navigator.pop(context, {
            'title': _title.text.trim(),
            'due_at': dueAt.toUtc().toIso8601String(),
            if (widget.task != null) 'status': _status,
          });
        },
        child: Text(widget.task == null ? 'Add task' : 'Save changes'),
      ),
    ],
  );
}

class _EventDialog extends StatefulWidget {
  const _EventDialog({required this.initialDate, this.initialEvent});

  final DateTime initialDate;
  final Map<String, dynamic>? initialEvent;

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _date = TextEditingController();
  final _time = TextEditingController(text: '09:00');
  final _endTime = TextEditingController(text: '10:00');
  String _category = 'study';
  String _recurrence = 'none';
  String? _dateError;
  String? _timeError;

  @override
  void initState() {
    super.initState();
    final event = widget.initialEvent;
    final start = DateTime.tryParse('${event?['start_at'] ?? ''}')?.toLocal();
    final end = DateTime.tryParse('${event?['end_at'] ?? ''}')?.toLocal();
    final date = start ?? widget.initialDate;
    if (event != null) {
      _title.text = event['title']?.toString() ?? '';
      const categories = {
        'lecture',
        'lab',
        'study',
        'assignment',
        'exam',
        'personal',
        'break',
      };
      final category = event['category']?.toString() ?? 'study';
      if (categories.contains(category)) _category = category;
      _recurrence = event['recurrence']?.toString() == 'weekly'
          ? 'weekly'
          : 'none';
      if (start != null) {
        _time.text = '${_twoDigits(start.hour)}:${_twoDigits(start.minute)}';
      }
      if (end != null) {
        _endTime.text = '${_twoDigits(end.hour)}:${_twoDigits(end.minute)}';
      }
    }
    _date.text =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _title.dispose();
    _date.dispose();
    _time.dispose();
    _endTime.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.initialEvent == null
            ? 'Add calendar event'
            : 'Edit calendar event',
      ),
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
                decoration: const InputDecoration(labelText: 'Event title'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a title'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(
                    value: 'lecture',
                    child: Text('Lecture / class'),
                  ),
                  DropdownMenuItem(
                    value: 'lab',
                    child: Text('Lab / practical'),
                  ),
                  DropdownMenuItem(value: 'study', child: Text('Study block')),
                  DropdownMenuItem(
                    value: 'assignment',
                    child: Text('Assignment'),
                  ),
                  DropdownMenuItem(value: 'exam', child: Text('Exam / quiz')),
                  DropdownMenuItem(value: 'personal', child: Text('Personal')),
                  DropdownMenuItem(value: 'break', child: Text('Break')),
                ],
                onChanged: (value) =>
                    setState(() => _category = value ?? 'study'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _recurrence,
                decoration: const InputDecoration(labelText: 'Repeat'),
                items: const [
                  DropdownMenuItem(
                    value: 'none',
                    child: Text('Does not repeat'),
                  ),
                  DropdownMenuItem(value: 'weekly', child: Text('Every week')),
                ],
                onChanged: (value) =>
                    setState(() => _recurrence = value ?? 'none'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _date,
                      decoration: InputDecoration(
                        labelText: 'Date',
                        hintText: 'YYYY-MM-DD',
                        errorText: _dateError,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _time,
                      decoration: InputDecoration(
                        labelText: 'Starts (24h)',
                        hintText: 'HH:MM',
                        errorText: _timeError,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _endTime,
                      decoration: const InputDecoration(
                        labelText: 'Ends (24h)',
                        hintText: 'HH:MM',
                      ),
                    ),
                  ),
                ],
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
            final date = DateTime.tryParse(_date.text.trim());
            final dateValid =
                date != null &&
                RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(_date.text.trim());
            final timeMatch = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')
                .firstMatch(_time.text.trim());
            final endMatch = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')
                .firstMatch(_endTime.text.trim());
            setState(() {
              _dateError = dateValid ? null : 'Enter YYYY-MM-DD';
              _timeError = timeMatch == null || endMatch == null
                  ? 'Enter valid HH:MM times'
                  : null;
            });
            if (!_formKey.currentState!.validate() ||
                !dateValid ||
                timeMatch == null ||
                endMatch == null) {
              return;
            }

            final parts = _time.text.trim().split(':');
            final localDateTime = DateTime(
              date.year,
              date.month,
              date.day,
              int.parse(parts[0]),
              int.parse(parts[1]),
            );
            final endParts = _endTime.text.trim().split(':');
            var localEnd = DateTime(
              date.year,
              date.month,
              date.day,
              int.parse(endParts[0]),
              int.parse(endParts[1]),
            );
            if (!localEnd.isAfter(localDateTime)) {
              localEnd = localEnd.add(const Duration(days: 1));
            }
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'category': _category,
              'start_at': localDateTime.toUtc().toIso8601String(),
              'end_at': localEnd.toUtc().toIso8601String(),
              'recurrence': _recurrence,
              'recurrence_end': null,
              'status': 'planned',
            });
          },
          child: Text(
            widget.initialEvent == null ? 'Add event' : 'Save changes',
          ),
        ),
      ],
    );
  }
}

class _HealthDialog extends StatefulWidget {
  const _HealthDialog();

  @override
  State<_HealthDialog> createState() => _HealthDialogState();
}

class _HealthDialogState extends State<_HealthDialog> {
  final _formKey = GlobalKey<FormState>();
  final _metric = TextEditingController();
  final _value = TextEditingController();
  final _unit = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _metric.dispose();
    _value.dispose();
    _unit.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Log Health Metric'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _metric,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Metric (e.g., Weight, Blood Pressure)',
                ),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _value,
                      decoration: const InputDecoration(
                        labelText: 'Value (e.g., 75.5)',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (val) =>
                          val == null || double.tryParse(val) == null
                          ? 'Must be a number'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _unit,
                      decoration: const InputDecoration(
                        labelText: 'Unit (e.g., kg)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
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
              'metric': _metric.text.trim(),
              'value': double.parse(_value.text.trim()),
              'unit': _unit.text.trim(),
              'notes': _notes.text.trim(),
            });
          },
          child: const Text('Log Health'),
        ),
      ],
    );
  }
}

class _MedicineDialog extends StatefulWidget {
  const _MedicineDialog();

  @override
  State<_MedicineDialog> createState() => _MedicineDialogState();
}

class _MedicineDialogState extends State<_MedicineDialog> {
  final _formKey = GlobalKey<FormState>();
  final _medicineName = TextEditingController();
  final _dose = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _medicineName.dispose();
    _dose.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Log Medicine'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _medicineName,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Medicine Name'),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dose,
                decoration: const InputDecoration(
                  labelText: 'Dose (e.g., 500mg)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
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
              'medicine_name': _medicineName.text.trim(),
              'status': 'taken',
              'dose': _dose.text.trim(),
              'notes': _notes.text.trim(),
            });
          },
          child: const Text('Log Medicine'),
        ),
      ],
    );
  }
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({required this.initialDate, this.initialReminder});

  final DateTime initialDate;
  final Map<String, dynamic>? initialReminder;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  final _title = TextEditingController();
  late DateTime _date;
  TimeOfDay _time = TimeOfDay.fromDateTime(
    DateTime.now().add(const Duration(minutes: 5)),
  );
  String _category = 'study';
  String _recurrence = 'none';

  @override
  void initState() {
    super.initState();
    final reminder = widget.initialReminder;
    final scheduled = DateTime.tryParse('${reminder?['remind_at'] ?? ''}')
        ?.toLocal();
    _date = DateUtils.dateOnly(scheduled ?? widget.initialDate);
    if (reminder != null) {
      _title.text = reminder['title']?.toString() ?? '';
      final category = reminder['category']?.toString() ?? 'study';
      const categories = {
        'study',
        'break',
        'class',
        'assignment',
        'medicine',
        'custom',
      };
      if (categories.contains(category)) _category = category;
      final recurrence = reminder['recurrence']?.toString() ?? 'none';
      if ({'none', 'daily', 'weekly'}.contains(recurrence)) {
        _recurrence = recurrence;
      }
      if (scheduled != null) {
        _time = TimeOfDay.fromDateTime(scheduled);
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.initialReminder == null ? 'New reminder' : 'Edit reminder',
    ),
    content: SizedBox(
      width: 420,
      child: ListView(
        shrinkWrap: true,
        children: [
          TextField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'What should you remember?',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Type'),
            items: const [
              DropdownMenuItem(value: 'study', child: Text('Study session')),
              DropdownMenuItem(value: 'break', child: Text('Break')),
              DropdownMenuItem(value: 'class', child: Text('Class / lab')),
              DropdownMenuItem(value: 'assignment', child: Text('Assignment')),
              DropdownMenuItem(value: 'medicine', child: Text('Medicine')),
              DropdownMenuItem(value: 'custom', child: Text('Custom')),
            ],
            onChanged: (value) => setState(() => _category = value ?? 'study'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _recurrence,
            decoration: const InputDecoration(labelText: 'Repeat'),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('Once')),
              DropdownMenuItem(value: 'daily', child: Text('Every day')),
              DropdownMenuItem(value: 'weekly', child: Text('Every week')),
            ],
            onChanged: (value) => setState(() => _recurrence = value ?? 'none'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (date != null && mounted) {
                      setState(() => _date = DateUtils.dateOnly(date));
                    }
                  },
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text('${_date.day}/${_date.month}/${_date.year}'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: _time,
                  );
                  if (time != null && mounted) setState(() => _time = time);
                },
                icon: const Icon(Icons.schedule_rounded),
                label: Text(_time.format(context)),
              ),
            ],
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
          final title = _title.text.trim();
          if (title.isEmpty) {
            showAppMessage(context, 'Enter a reminder title.', isError: true);
            return;
          }
          final local = DateTime(
            _date.year,
            _date.month,
            _date.day,
            _time.hour,
            _time.minute,
          );
          Navigator.pop(context, {
            'title': title,
            'category': _category,
            'recurrence': _recurrence,
            'enabled': true,
            'remind_at': local.toUtc().toIso8601String(),
          });
        },
        child: Text(
          widget.initialReminder == null ? 'Save reminder' : 'Save changes',
        ),
      ),
    ],
  );
}
