import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';
import 'focus_mode_page.dart';

class TasksPage extends StatefulWidget {
  const TasksPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  late Future<List<List<Map<String, dynamic>>>> _data;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _data = _loadData();
    widget.dataRevision.addListener(_onDataChanged);
  }

  @override
  void didUpdateWidget(covariant TasksPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataRevision != widget.dataRevision) {
      oldWidget.dataRevision.removeListener(_onDataChanged);
      widget.dataRevision.addListener(_onDataChanged);
      _refresh();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    widget.dataRevision.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() => _refresh();
  Future<void> _refresh() async {
    final nextData = await _loadData();
    if (!mounted) return;
    setState(() {
      _data = Future.value(nextData);
    });
  }

  Future<List<List<Map<String, dynamic>>>> _loadData() => Future.wait([
    widget.client.list('tasks'),
    widget.client.list('projects'),
  ]);

  Future<void> _createTask() async {
    final projects = await widget.client.list('projects');
    if (!mounted) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _TaskDialog(projects: projects),
    );
    if (values == null) return;
    try {
      await widget.client.create('tasks', values);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Task added.');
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

        final tasks = snapshot.data![0];
        final projects = snapshot.data![1];

        final sortedTasks = [...tasks]
          ..sort((a, b) {
            final aDue = DateTime.tryParse('${a['due_at'] ?? ''}')?.toLocal();
            final bDue = DateTime.tryParse('${b['due_at'] ?? ''}')?.toLocal();
            if (aDue == null || bDue == null) {
              return aDue == null ? (bDue == null ? 0 : 1) : -1;
            }
            return aDue.compareTo(bDue);
          });
        final visibleTasks = _searchQuery.isEmpty
            ? sortedTasks
            : sortedTasks
                  .where(
                    (task) =>
                        '${task['title'] ?? ''}'.toLowerCase().contains(
                          _searchQuery,
                        ) ||
                        '${task['description'] ?? ''}'.toLowerCase().contains(
                          _searchQuery,
                        ),
                  )
                  .toList();
        final openCount = tasks
            .where((task) => task['status'] != 'completed')
            .length;
        final completedCount = tasks
            .where((task) => task['status'] == 'completed')
            .length;

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    kPagePaddingH,
                    kPagePaddingV,
                    kPagePaddingH,
                    10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        title: 'Tasks',
                        subtitle: 'Open work, including overdue, today, and future tasks, beside completed work.',
                        action: FilledButton.icon(
                          onPressed: _createTask,
                          icon: const Icon(Icons.add),
                          label: const Text('New task'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Panel(
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${tasks.length} tasks',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Text(
                              '$openCount open',
                              style: const TextStyle(color: appCyan),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              '$completedCount completed',
                              style: const TextStyle(color: appGreen),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _searchController,
                        decoration: const InputDecoration(
                          hintText: 'Find a task',
                          prefixIcon: Icon(Icons.search_rounded),
                          isDense: true,
                        ),
                        onChanged: (value) => setState(
                          () => _searchQuery = value.trim().toLowerCase(),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: kPagePaddingH,
                    ),
                    child: _TaskColumns(
                      tasks: visibleTasks,
                      projects: projects,
                      client: widget.client,
                      onDataChanged: widget.onDataChanged,
                      onCreate: _createTask,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TaskColumns extends StatelessWidget {
  const _TaskColumns({
    required this.tasks,
    required this.projects,
    required this.client,
    required this.onDataChanged,
    required this.onCreate,
  });

  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> projects;
  final BackendClient client;
  final VoidCallback onDataChanged;
  final Future<void> Function() onCreate;

  @override
  Widget build(BuildContext context) {
    final open = tasks.where((task) => task['status'] != 'completed').toList();
    final completed =
        tasks.where((task) => task['status'] == 'completed').toList()..sort(
          (a, b) => '${b['updated_at'] ?? b['created_at'] ?? ''}'.compareTo(
            '${a['updated_at'] ?? a['created_at'] ?? ''}',
          ),
        );

    Widget column(
      String title,
      List<Map<String, dynamic>> items,
      Color color, {
      bool compactEmpty = false,
    }
    ) => Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: compactEmpty ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Row(
            children: [
              Icon(
                title == 'Completed'
                    ? Icons.check_circle_outline_rounded
                    : Icons.pending_actions_rounded,
                color: color,
                size: 19,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              StatusBadge(label: '${items.length}', color: color),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty && compactEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Icon(
                    title == 'Completed'
                        ? Icons.check_circle_outline_rounded
                        : Icons.inbox_outlined,
                    color: appMuted,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title == 'Completed'
                          ? 'Completed tasks will appear here.'
                          : 'No open tasks. Add a task or adjust your search.',
                      style: const TextStyle(color: appMuted),
                    ),
                  ),
                ],
              ),
            )
          else
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        title == 'Completed'
                            ? 'Completed tasks will appear here.'
                            : 'No open tasks. Add a task or adjust your search.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: appMuted),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        for (final task in items)
                          _TaskRow(
                            key: ValueKey('${task['id']}'),
                            task: task,
                            projects: projects,
                            client: client,
                            onDataChanged: onDataChanged,
                          ),
                      ],
                    ),
            ),
          if (items.isEmpty && title != 'Completed')
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('New task'),
              ),
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compactEmpty = open.isEmpty && completed.isEmpty;
        final left = column(
          'Open / Incomplete',
          open,
          appCyan,
          compactEmpty: compactEmpty,
        );
        final right = column(
          'Completed',
          completed,
          appGreen,
          compactEmpty: compactEmpty,
        );
        if (constraints.maxWidth < 760) {
          if (compactEmpty) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                left,
                const SizedBox(height: 12),
                right,
              ],
            );
          }
          return Column(
            children: [
              Expanded(child: left),
              const SizedBox(height: 12),
              Expanded(child: right),
            ],
          );
        }
        if (compactEmpty) {
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: 190,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 14),
                  Expanded(child: right),
                ],
              ),
            ),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 14),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

class _TaskRow extends StatefulWidget {
  const _TaskRow({
    super.key,
    required this.task,
    required this.projects,
    required this.client,
    required this.onDataChanged,
  });

  final Map<String, dynamic> task;
  final List<Map<String, dynamic>> projects;
  final BackendClient client;
  final VoidCallback onDataChanged;

  @override
  State<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<_TaskRow> {
  bool _expanded = false;
  Future<List<Map<String, dynamic>>>? _subtasks;

  void _ensureSubtasksLoaded() {
    _subtasks ??= widget.client.listSubtasks('${widget.task['id']}');
  }

  void _reloadSubtasks() {
    if (mounted) {
      setState(() {
        _subtasks = widget.client.listSubtasks('${widget.task['id']}');
      });
    }
  }

  Future<void> _toggle(bool completed) async {
    try {
      await widget.client.update('tasks', '${widget.task['id']}', {
        'status': completed ? 'completed' : 'pending',
      });
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _changeStatus(String status) async {
    try {
      await widget.client.update('tasks', '${widget.task['id']}', {
        'status': status,
      });
      widget.onDataChanged();
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _startFocus() async {
    final task = widget.task;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FocusModePage(
          client: widget.client,
          subject: '${task['title'] ?? 'Study'}',
          countdown: true,
          minutes: 25,
          taskId: '${task['id']}',
          goalId: task['goal_id']?.toString(),
          roadmapItemId: task['roadmap_item_id']?.toString(),
        ),
      ),
    );
    if (saved == true) widget.onDataChanged();
  }

  Future<void> _editTask() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _TaskDialog(task: widget.task, projects: widget.projects),
    );
    if (values == null) return;
    try {
      await widget.client.update('tasks', '${widget.task['id']}', values);
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _deleteTask() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('“${widget.task['title']}” will be deleted.'),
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
      await widget.client.delete('tasks', '${widget.task['id']}');
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _addSubtask() async {
    final title = await showDialog<String>(
      context: context,
      builder: (context) {
        final ctrl = TextEditingController();
        return AlertDialog(
          title: const Text('Add subtask'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
    if (title == null || title.isEmpty) return;
    try {
      await widget.client.createSubtask('${widget.task['id']}', {
        'title': title,
      });
      _reloadSubtasks();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _toggleSubtask(
    Map<String, dynamic> subtask,
    bool completed,
  ) async {
    try {
      await widget.client.updateSubtask('${subtask['id']}', {
        'status': completed ? 'completed' : 'pending',
      });
      _reloadSubtasks();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _deleteSubtask(Map<String, dynamic> subtask) async {
    try {
      await widget.client.deleteSubtask('${subtask['id']}');
      _reloadSubtasks();
    } catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final completed = widget.task['status'] == 'completed';
    final priority = widget.task['priority']?.toString() ?? 'normal';
    final rawStatus = widget.task['status']?.toString() ?? 'pending';
    final due = DateTime.tryParse('${widget.task['due_at'] ?? ''}')?.toLocal();
    final today = DateUtils.dateOnly(DateTime.now());
    final isOverdue =
        !completed &&
        rawStatus != 'cancelled' &&
        due != null &&
        DateUtils.dateOnly(due).isBefore(today);
    final color = switch (priority) {
      'high' => appRed,
      'low' => appGreen,
      _ => appCyan,
    };

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: appBorder)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: completed,
                  onChanged: (value) => _toggle(value ?? false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.task['title']?.toString() ?? 'Untitled task',
                  style: TextStyle(
                    fontSize: 14,
                    decoration: completed ? TextDecoration.lineThrough : null,
                    color: completed ? appMuted : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              if (due != null) ...[
                Text(
                  '${isOverdue ? 'Overdue · ' : ''}${formatDateTime(widget.task['due_at'])}',
                  style: TextStyle(
                    color: isOverdue ? appRed : appMuted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              if (rawStatus == 'in_progress') ...[
                const StatusBadge(label: 'in progress', color: appAmber),
                const SizedBox(width: 6),
              ] else if (rawStatus == 'cancelled') ...[
                const StatusBadge(label: 'cancelled', color: appMuted),
                const SizedBox(width: 6),
              ],
              StatusBadge(label: priority, color: color),
              const SizedBox(width: 4),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                ),
                onPressed: () {
                  setState(() {
                    _expanded = !_expanded;
                    if (_expanded) _ensureSubtasksLoaded();
                  });
                },
              ),
              const SizedBox(width: 4),
              PopupMenuButton<String>(
                tooltip: 'Task status',
                padding: EdgeInsets.zero,
                iconSize: 20,
                onSelected: (value) {
                  if (value == 'edit') {
                    _editTask();
                  } else if (value == 'delete') {
                    _deleteTask();
                  } else if (value == 'focus') {
                    _startFocus();
                  } else {
                    _changeStatus(value);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'pending', child: Text('To do')),
                  PopupMenuItem(
                    value: 'in_progress',
                    child: Text('In progress'),
                  ),
                  PopupMenuItem(value: 'completed', child: Text('Completed')),
                  PopupMenuItem(value: 'cancelled', child: Text('Cancelled')),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'focus',
                    child: Text('Start 25-minute focus'),
                  ),
                  PopupMenuItem(value: 'edit', child: Text('Edit task')),
                  PopupMenuItem(value: 'delete', child: Text('Delete task')),
                ],
              ),
            ],
          ),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.only(left: 48, bottom: 8),
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _subtasks,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Error: ${snapshot.error}',
                    style: const TextStyle(color: appRed),
                  );
                }
                if (!snapshot.hasData) {
                  return const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  );
                }
                final subtasks = snapshot.data!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final st in subtasks)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: Checkbox(
                                value: st['status'] == 'completed',
                                onChanged: (v) =>
                                    _toggleSubtask(st, v ?? false),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${st['title']}',
                                style: TextStyle(
                                  fontSize: 13,
                                  decoration: st['status'] == 'completed'
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: st['status'] == 'completed'
                                      ? appMuted
                                      : null,
                                ),
                              ),
                            ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              iconSize: 16,
                              icon: const Icon(Icons.close, color: appMuted),
                              onPressed: () => _deleteSubtask(st),
                            ),
                          ],
                        ),
                      ),
                    TextButton.icon(
                      onPressed: _addSubtask,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text(
                        'Add subtask',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

class _TaskDialog extends StatefulWidget {
  const _TaskDialog({this.task, required this.projects});

  final Map<String, dynamic>? task;
  final List<Map<String, dynamic>> projects;

  @override
  State<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<_TaskDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  DateTime? _dueAt;
  String _priority = 'normal';
  String? _projectId;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    if (task == null) return;
    _title.text = task['title']?.toString() ?? '';
    _description.text = task['description']?.toString() ?? '';
    _priority = task['priority']?.toString() ?? 'normal';
    _projectId = task['project_id']?.toString();
    _dueAt = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _selectDueDate() async {
    final now = DateTime.now();
    final initialDate = _dueAt != null ? _dueAt! : now;
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 1, now.month, now.day),
      lastDate: DateTime(now.year + 20),
    );
    if (selected != null) {
      setState(() {
        _dueAt = DateTime(selected.year, selected.month, selected.day, 23, 59);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.projects.isNotEmpty &&
        _projectId != null &&
        !widget.projects.any((p) => '${p['id']}' == _projectId)) {
      _projectId = null;
    }
    return AlertDialog(
      title: Text(widget.task == null ? 'Create task' : 'Edit task'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Task title'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a title'
                    : null,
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
              const SizedBox(height: 12),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Due date',
                  isDense: true,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _dueAt == null
                            ? 'No due date'
                            : formatDateTime(_dueAt!.toIso8601String()),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Choose due date',
                      onPressed: _selectDueDate,
                      icon: const Icon(Icons.calendar_month_rounded),
                    ),
                    if (_dueAt != null)
                      IconButton(
                        tooltip: 'Clear due date',
                        onPressed: () => setState(() => _dueAt = null),
                        icon: const Icon(Icons.clear_rounded),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _priority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('Low')),
                        DropdownMenuItem(
                          value: 'normal',
                          child: Text('Normal'),
                        ),
                        DropdownMenuItem(value: 'high', child: Text('High')),
                      ],
                      onChanged: (value) =>
                          setState(() => _priority = value ?? 'normal'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _projectId,
                      decoration: const InputDecoration(labelText: 'Project'),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('None'),
                        ),
                        for (final p in widget.projects)
                          DropdownMenuItem(
                            value: '${p['id']}',
                            child: Text('${p['name']}'),
                          ),
                      ],
                      onChanged: (value) => setState(() => _projectId = value),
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
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'description': _description.text.trim().isEmpty
                  ? null
                  : _description.text.trim(),
              'priority': _priority,
              'due_at': _dueAt?.toUtc().toIso8601String(),
              'project_id': _projectId,
            });
          },
          child: Text(widget.task == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}
