import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';
import 'focus_mode_page.dart';

class RoadmapsPage extends StatefulWidget {
  const RoadmapsPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });
  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;
  @override
  State<RoadmapsPage> createState() => _RoadmapsPageState();
}

class _RoadmapsPageState extends State<RoadmapsPage> {
  late Future<List<Map<String, dynamic>>> _roadmaps;
  String _viewMode = 'outline';
  @override
  void initState() {
    super.initState();
    _roadmaps = widget.client.list('roadmaps');
    widget.dataRevision.addListener(_changed);
  }

  @override
  void dispose() {
    widget.dataRevision.removeListener(_changed);
    super.dispose();
  }

  void _changed() => _refresh();
  void _refresh() => setState(() => _roadmaps = widget.client.list('roadmaps'));
  Future<void> _create() async {
    final goals = await widget.client.list('goals');
    final active = goals.where((goal) => goal['status'] == 'active').toList();
    if (!mounted || active.isEmpty) {
      if (mounted) {
        showAppMessage(
          context,
          'Create an active goal before creating a roadmap.',
          isError: true,
        );
      }
      return;
    }
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _RoadmapDialog(goals: active),
    );
    if (data == null) return;
    try {
      await widget.client.create('roadmaps', data);
      widget.onDataChanged();
      _refresh();
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _generate() async {
    final goals = await widget.client.list('goals');
    final active = goals.where((goal) => goal['status'] == 'active').toList();
    if (!mounted || active.isEmpty) {
      if (mounted) {
        showAppMessage(
          context,
          'Create an active goal before generating a roadmap.',
          isError: true,
        );
      }
      return;
    }
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _AiRoadmapDialog(goals: active),
    );
    if (data == null) return;
    try {
      final result = await widget.client.generateRoadmap(data);
      widget.onDataChanged();
      _refresh();
      if (mounted) {
        showAppMessage(
          context,
          '${result['days_created']} daily study actions created from '
          '${result['topics_detected']} topics.',
        );
      }
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, '$error', isError: true);
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _roadmaps,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return LoadFailure(message: '${snapshot.error}', onRetry: _refresh);
      }
      if (!snapshot.hasData) {
        return const PageLoadingState();
      }
      final roadmaps = snapshot.data!;
      return PageBody(
        padding: kPagePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: 'Roadmaps',
              subtitle:
                  'Turn an active goal into ordered, dated, executable work.',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: _generate,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Plan with AI'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _create,
                    icon: const Icon(Icons.add),
                    label: const Text('New roadmap'),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'outline',
                      icon: Icon(Icons.account_tree_outlined),
                      label: Text('Outline'),
                    ),
                    ButtonSegment(
                      value: 'timeline',
                      icon: Icon(Icons.view_timeline_outlined),
                      label: Text('Timeline'),
                    ),
                  ],
                  selected: {_viewMode},
                  onSelectionChanged: (value) =>
                      setState(() => _viewMode = value.first),
                ),
              ),
            ),
            if (roadmaps.isEmpty)
              const Panel(
                child: EmptyState(
                  icon: Icons.account_tree_outlined,
                  title: 'No roadmaps yet',
                  message: 'Create a roadmap, then add milestones and actions.',
                ),
              ),
            for (final roadmap in roadmaps)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _RoadmapCard(
                  key: ValueKey('${roadmap['id']}'),
                  roadmap: roadmap,
                  viewMode: _viewMode,
                  client: widget.client,
                  onChanged: () {
                    widget.onDataChanged();
                    _refresh();
                  },
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _RoadmapCard extends StatefulWidget {
  const _RoadmapCard({
    required this.roadmap,
    required this.viewMode,
    required this.client,
    required this.onChanged,
    super.key,
  });
  final Map<String, dynamic> roadmap;
  final String viewMode;
  final BackendClient client;
  final VoidCallback onChanged;
  @override
  State<_RoadmapCard> createState() => _RoadmapCardState();
}

class _RoadmapCardState extends State<_RoadmapCard> {
  late Future<Map<String, dynamic>> _detail;
  bool _expanded = false;
  @override
  void initState() {
    super.initState();
    _detail = _load();
  }

  Future<Map<String, dynamic>> _load() =>
      widget.client.get('roadmaps/${widget.roadmap['id']}');
  void _reload() {
    setState(() => _detail = _load());
    widget.onChanged();
  }

  Future<void> _addMilestone() async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) =>
          const _TitleDialog(title: 'Add milestone', label: 'Milestone title'),
    );
    if (data == null) return;
    try {
      await widget.client.create(
        'roadmaps/${widget.roadmap['id']}/milestones',
        data,
      );
      _reload();
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _editRoadmap(Map<String, dynamic> roadmap) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _RoadmapDialog(goals: const [], roadmap: roadmap),
    );
    if (data == null) return;
    data.remove('goal_id');
    try {
      await widget.client.update('roadmaps', '${roadmap['id']}', data);
      _reload();
      if (mounted) showAppMessage(context, 'Roadmap updated.');
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _deleteRoadmap(Map<String, dynamic> roadmap) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete roadmap?'),
        content: Text(
          '“${roadmap['title']}” and its milestones and actions will be deleted.',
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
      await widget.client.delete('roadmaps', '${roadmap['id']}');
      widget.onChanged();
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _addItem(List<Map<String, dynamic>> milestones) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ItemDialog(milestones: milestones),
    );
    if (data == null) return;
    try {
      await widget.client.create(
        'roadmaps/${widget.roadmap['id']}/items',
        data,
      );
      _reload();
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _checkIn(Map<String, dynamic> item) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CheckInDialog(title: '${item['title']}'),
    );
    if (data == null) return;
    try {
      await widget.client.createCheckIn(
        roadmapItemId: '${item['id']}',
        result: '${data['result']}',
        progressPercent: data['progress'] as int,
        reason: data['reason'] as String?,
      );
      _reload();
      if (mounted) showAppMessage(context, 'Check-in saved.');
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _startFocus(Map<String, dynamic> item) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FocusModePage(
          client: widget.client,
          subject: '${item['title'] ?? 'Study'}',
          countdown: true,
          minutes: 25,
          goalId: widget.roadmap['goal_id']?.toString(),
          roadmapItemId: item['id']?.toString(),
        ),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _editItem(Map<String, dynamic> item) async {
    final changes = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _RoadmapItemEditDialog(item: item),
    );
    if (changes == null) return;
    try {
      await widget.client.update('roadmap-items', '${item['id']}', changes);
      _reload();
      if (mounted) showAppMessage(context, 'Roadmap action updated.');
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  Future<void> _recover(List<Map<String, dynamic>> items) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _RecoveryDialog(items: items),
    );
    if (data == null) return;
    try {
      await widget.client.create(
        'roadmaps/${widget.roadmap['id']}/recovery',
        data,
      );
      _reload();
      if (mounted) showAppMessage(context, 'Recovery choice applied.');
    } on Exception catch (e) {
      if (mounted) showAppMessage(context, '$e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _detail,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Panel(child: Text('Could not load roadmap: ${snapshot.error}'));
      }
      if (!snapshot.hasData) {
        return const Panel(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
      final detail = snapshot.data!;
      // The endpoint returns a detail envelope. Reading the card title from
      // the list entry avoids a stale/missing value while the detail reloads.
      final roadmap = detail['roadmap'] is Map
          ? Map<String, dynamic>.from(detail['roadmap'] as Map)
          : widget.roadmap;
      final status = Map<String, dynamic>.from(detail['status'] as Map);
      final milestones = (detail['milestones'] as List? ?? [])
          .map((x) => Map<String, dynamic>.from(x as Map))
          .toList();
      final items = (detail['items'] as List? ?? [])
          .map((x) => Map<String, dynamic>.from(x as Map))
          .toList();
      final percent =
          double.tryParse('${status['progress_percent'] ?? 0}') ?? 0;
      final rawStatus = '${status['status'] ?? 'active'}'.toUpperCase();
      final roadmapStatus = switch (rawStatus) {
        'AT_RISK' => 'Needs a reset',
        'ON_TRACK' => 'On track',
        'COMPLETED' => 'Completed',
        'PAUSED' => 'Paused',
        _ => 'In progress',
      };
      final upcomingItems = items
          .where(
            (item) =>
                item['status'] == 'pending' || item['status'] == 'in_progress',
          )
          .toList();
      final nextItem = upcomingItems.isEmpty ? null : upcomingItems.first;
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${roadmap['title'] ?? 'Untitled roadmap'}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Chip(
                  avatar: Icon(
                    rawStatus == 'AT_RISK'
                        ? Icons.warning_amber_rounded
                        : rawStatus == 'COMPLETED'
                        ? Icons.check_circle_outline_rounded
                        : Icons.route_outlined,
                    size: 16,
                  ),
                  label: Text(roadmapStatus),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${percent.round()}% actual · ${status['expected_progress_percent']}% planned · ${status['delay_items']} item(s) behind',
              style: const TextStyle(color: appMuted),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (percent / 100).clamp(0, 1).toDouble(),
            ),
            const SizedBox(height: 12),
            if (milestones.isEmpty && items.isEmpty)
              const Text(
                'Add a milestone or your first concrete action.',
                style: TextStyle(color: appMuted),
              ),
            if (!_expanded && nextItem != null)
              _NextRoadmapAction(
                item: nextItem,
                onCheckIn: _checkIn,
                onFocus: _startFocus,
              ),
            if (!_expanded && nextItem == null && items.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Text(
                  'All roadmap actions are complete.',
                  style: TextStyle(color: appGreen),
                ),
              ),
            if (_expanded) ...[
              if (widget.viewMode == 'outline') ...[
                for (final milestone in milestones)
                  _MilestoneSection(
                    milestone: milestone,
                    items: items
                        .where(
                          (item) => item['milestone_id'] == milestone['id'],
                        )
                        .toList(),
                    onCheckIn: _checkIn,
                    onEdit: _editItem,
                    onFocus: _startFocus,
                  ),
                if (milestones.isEmpty && items.isNotEmpty)
                  _MilestoneSection(
                    milestone: const {'title': 'Actions'},
                    items: items,
                    onCheckIn: _checkIn,
                    onEdit: _editItem,
                    onFocus: _startFocus,
                  ),
              ] else ...[
                for (final item
                    in [...items]..sort(
                      (a, b) => '${a['planned_date'] ?? '9999-12-31'}'
                          .compareTo('${b['planned_date'] ?? '9999-12-31'}'),
                    ))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      item['status'] == 'completed'
                          ? Icons.check_circle_outline_rounded
                          : Icons.circle_outlined,
                      color: item['status'] == 'completed' ? appGreen : appCyan,
                    ),
                    title: Text('${item['title']}'),
                    subtitle: Text(
                      '${item['planned_date'] ?? 'Unscheduled'} · ${item['progress'] ?? 0}% complete',
                    ),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        if (item['status'] != 'completed')
                          IconButton(
                            tooltip: 'Start focus',
                            onPressed: () => _startFocus(item),
                            icon: const Icon(Icons.timer_outlined),
                          ),
                        if (item['status'] != 'completed')
                          IconButton(
                            tooltip: 'Check in',
                            onPressed: () => _checkIn(item),
                            icon: const Icon(Icons.task_alt_rounded),
                          ),
                        IconButton(
                          tooltip: 'Edit action',
                          onPressed: () => _editItem(item),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (items.isNotEmpty || milestones.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    icon: Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                    ),
                    label: Text(_expanded ? 'Collapse plan' : 'View full plan'),
                  ),
                TextButton.icon(
                  onPressed: _addMilestone,
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('Add milestone'),
                ),
                TextButton.icon(
                  onPressed: () => _addItem(milestones),
                  icon: const Icon(Icons.add),
                  label: const Text('Add action'),
                ),
                TextButton.icon(
                  onPressed: () => _recover(items),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Recover plan'),
                ),
                TextButton.icon(
                  onPressed: () => _editRoadmap(roadmap),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
                TextButton.icon(
                  onPressed: () => _deleteRoadmap(roadmap),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _NextRoadmapAction extends StatelessWidget {
  const _NextRoadmapAction({
    required this.item,
    required this.onCheckIn,
    required this.onFocus,
  });

  final Map<String, dynamic> item;
  final ValueChanged<Map<String, dynamic>> onCheckIn;
  final ValueChanged<Map<String, dynamic>> onFocus;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Row(
      children: [
        const Icon(Icons.play_circle_outline_rounded, color: appCyan, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Next up',
                style: TextStyle(color: appMuted, fontSize: 11),
              ),
              Text(
                '${item['title']}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              Text(
                '${item['planned_date'] ?? 'Unscheduled'}',
                style: const TextStyle(color: appMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Start 25-minute focus',
          onPressed: () => onFocus(item),
          icon: const Icon(Icons.timer_outlined),
        ),
        FilledButton.tonal(
          onPressed: () => onCheckIn(item),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: EdgeInsets.symmetric(horizontal: 12),
          ),
          child: const Text('Check in', style: TextStyle(fontSize: 12)),
        ),
      ],
    ),
  );
}

class _MilestoneSection extends StatelessWidget {
  const _MilestoneSection({
    required this.milestone,
    required this.items,
    required this.onCheckIn,
    required this.onEdit,
    required this.onFocus,
  });
  final Map<String, dynamic> milestone;
  final List<Map<String, dynamic>> items;
  final ValueChanged<Map<String, dynamic>> onCheckIn;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onFocus;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.only(top: 4, bottom: 4),
                  decoration: BoxDecoration(
                    color: appPanel,
                    border: Border.all(color: appCyan, width: 2),
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(child: Container(width: 2, color: appBorder)),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${milestone['title']}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'No actions yet.',
                        style: TextStyle(color: appMuted),
                      ),
                    ),
                  for (final item in items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        item['status'] == 'completed'
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: item['status'] == 'completed'
                            ? appGreen
                            : appMuted,
                      ),
                      title: Text('${item['title']}'),
                      subtitle: Text(
                        '${item['planned_date'] ?? 'Unscheduled'} · ${item['progress'] ?? 0}%',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (item['status'] == 'completed')
                            const Text(
                              'Complete',
                              style: TextStyle(color: appGreen),
                            )
                          else
                            IconButton(
                              tooltip: 'Start 25-minute focus',
                              onPressed: () => onFocus(item),
                              icon: const Icon(Icons.timer_outlined, size: 19),
                            ),
                          if (item['status'] != 'completed')
                            TextButton(
                              onPressed: () => onCheckIn(item),
                              child: const Text('Check in'),
                            ),
                          IconButton(
                            tooltip: 'Edit roadmap action',
                            onPressed: () => onEdit(item),
                            icon: const Icon(Icons.edit_outlined, size: 19),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _RoadmapItemEditDialog extends StatefulWidget {
  const _RoadmapItemEditDialog({required this.item});
  final Map<String, dynamic> item;

  @override
  State<_RoadmapItemEditDialog> createState() => _RoadmapItemEditDialogState();
}

class _RoadmapItemEditDialogState extends State<_RoadmapItemEditDialog> {
  late final TextEditingController _title;
  late final TextEditingController _date;
  late final TextEditingController _progress;
  late String _status;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: '${widget.item['title'] ?? ''}');
    _date = TextEditingController(text: '${widget.item['planned_date'] ?? ''}');
    _progress = TextEditingController(text: '${widget.item['progress'] ?? 0}');
    _status = '${widget.item['status'] ?? 'pending'}';
  }

  @override
  void dispose() {
    _title.dispose();
    _date.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit roadmap action'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Action'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _date,
            decoration: const InputDecoration(
              labelText: 'Planned date',
              hintText: 'YYYY-MM-DD',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: const [
              DropdownMenuItem(value: 'pending', child: Text('Pending')),
              DropdownMenuItem(
                value: 'in_progress',
                child: Text('In progress'),
              ),
              DropdownMenuItem(value: 'completed', child: Text('Completed')),
              DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
            ],
            onChanged: (value) => setState(() => _status = value ?? _status),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _progress,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Progress (0–100)'),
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
          final progress = int.tryParse(_progress.text.trim());
          if (_title.text.trim().isEmpty ||
              progress == null ||
              progress < 0 ||
              progress > 100) {
            showAppMessage(
              context,
              'Enter an action and progress between 0 and 100.',
              isError: true,
            );
            return;
          }
          Navigator.pop(context, {
            'title': _title.text.trim(),
            'planned_date': _date.text.trim().isEmpty
                ? null
                : _date.text.trim(),
            'status': _status,
            'progress': progress,
          });
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _AiRoadmapDialog extends StatefulWidget {
  const _AiRoadmapDialog({required this.goals});
  final List<Map<String, dynamic>> goals;

  @override
  State<_AiRoadmapDialog> createState() => _AiRoadmapDialogState();
}

class _AiRoadmapDialogState extends State<_AiRoadmapDialog> {
  final _title = TextEditingController();
  final _topics = TextEditingController();
  final _start = TextEditingController(text: _date(DateTime.now()));
  final _target = TextEditingController(
    text: _date(DateTime.now().add(const Duration(days: 89))),
  );
  String? _goalId;
  int _daysPerWeek = 7;

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _title.dispose();
    _topics.dispose();
    _start.dispose();
    _target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _goalId ??= '${widget.goals.first['id']}';
    return AlertDialog(
      title: const Text('AI study roadmap'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Paste your syllabus, topics, or a paragraph. The planner estimates complexity, gives harder topics more time, and creates one editable action for every study day.',
                style: TextStyle(color: appMuted),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _goalId,
                decoration: const InputDecoration(labelText: 'Goal'),
                items: [
                  for (final goal in widget.goals)
                    DropdownMenuItem(
                      value: '${goal['id']}',
                      child: Text('${goal['title']}'),
                    ),
                ],
                onChanged: (value) => setState(() => _goalId = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Roadmap title',
                  hintText: 'e.g. DSA in 3 months',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _topics,
                minLines: 7,
                maxLines: 12,
                decoration: const InputDecoration(
                  labelText: 'Topics or syllabus',
                  hintText: 'Arrays\nLinked lists\nTrees and graphs\nDynamic programming',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _start,
                      decoration: const InputDecoration(
                        labelText: 'Start date',
                        hintText: 'YYYY-MM-DD',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _target,
                      decoration: const InputDecoration(
                        labelText: 'Target date',
                        hintText: 'YYYY-MM-DD',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _daysPerWeek,
                decoration: const InputDecoration(
                  labelText: 'Study days each week',
                ),
                items: const [
                  DropdownMenuItem(value: 7, child: Text('Every day')),
                  DropdownMenuItem(value: 6, child: Text('6 days')),
                  DropdownMenuItem(value: 5, child: Text('Weekdays only')),
                ],
                onChanged: (value) => setState(() => _daysPerWeek = value ?? 7),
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
        FilledButton.icon(
          onPressed: () {
            if (_title.text.trim().isEmpty ||
                _topics.text.trim().length < 3 ||
                DateTime.tryParse(_start.text.trim()) == null ||
                DateTime.tryParse(_target.text.trim()) == null) {
              showAppMessage(
                context,
                'Add a title, topics, and valid start and target dates.',
                isError: true,
              );
              return;
            }
            Navigator.pop(context, {
              'goal_id': _goalId,
              'title': _title.text.trim(),
              'topics': _topics.text.trim(),
              'start_date': _start.text.trim(),
              'target_date': _target.text.trim(),
              'study_days_per_week': _daysPerWeek,
            });
          },
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Generate daily plan'),
        ),
      ],
    );
  }
}

class _RoadmapDialog extends StatefulWidget {
  const _RoadmapDialog({required this.goals, this.roadmap});
  final List<Map<String, dynamic>> goals;
  final Map<String, dynamic>? roadmap;
  @override
  State<_RoadmapDialog> createState() => _RoadmapDialogState();
}

class _RoadmapDialogState extends State<_RoadmapDialog> {
  final title = TextEditingController();
  final target = TextEditingController();
  String? goalId;
  String pace = 'manual';
  @override
  void initState() {
    super.initState();
    final roadmap = widget.roadmap;
    if (roadmap == null) return;
    title.text = roadmap['title']?.toString() ?? '';
    target.text = roadmap['target_date']?.toString() ?? '';
    pace = roadmap['pace_type']?.toString() ?? pace;
    goalId = roadmap['goal_id']?.toString();
  }

  @override
  void dispose() {
    title.dispose();
    target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.roadmap == null && widget.goals.isNotEmpty) {
      goalId ??= '${widget.goals.first['id']}';
    }
    return AlertDialog(
      title: Text(widget.roadmap == null ? 'Create roadmap' : 'Edit roadmap'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Roadmap title'),
            ),
            const SizedBox(height: 12),
            if (widget.roadmap == null) ...[
              DropdownButtonFormField<String>(
                initialValue: goalId,
                decoration: const InputDecoration(labelText: 'Goal'),
                items: [
                  for (final goal in widget.goals)
                    DropdownMenuItem(
                      value: '${goal['id']}',
                      child: Text('${goal['title']}'),
                    ),
                ],
                onChanged: (value) => setState(() => goalId = value),
              ),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              initialValue: pace,
              decoration: const InputDecoration(labelText: 'Pace'),
              items: const [
                DropdownMenuItem(value: 'manual', child: Text('Manual dates')),
                DropdownMenuItem(
                  value: 'daily',
                  child: Text('One action per day'),
                ),
                DropdownMenuItem(
                  value: 'fixed_target',
                  child: Text('Fixed target date'),
                ),
              ],
              onChanged: (value) => setState(() => pace = value ?? pace),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: target,
              decoration: const InputDecoration(
                labelText: 'Target date (optional)',
                hintText: 'YYYY-MM-DD',
              ),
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
            if (title.text.trim().isNotEmpty) {
              Navigator.pop(context, {
                'goal_id': goalId,
                'title': title.text.trim(),
                'target_date': target.text.trim().isEmpty
                    ? null
                    : target.text.trim(),
                'pace_type': pace,
              });
            }
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}

class _TitleDialog extends StatefulWidget {
  const _TitleDialog({required this.title, required this.label});
  final String title, label;
  @override
  State<_TitleDialog> createState() => _TitleDialogState();
}

class _TitleDialogState extends State<_TitleDialog> {
  final value = TextEditingController();
  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 400,
      child: TextField(
        controller: value,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (value.text.trim().isNotEmpty) {
            Navigator.pop(context, {'title': value.text.trim()});
          }
        },
        child: const Text('Add'),
      ),
    ],
  );
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({required this.milestones});
  final List<Map<String, dynamic>> milestones;
  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  final title = TextEditingController();
  final date = TextEditingController();
  String? milestoneId;
  @override
  void initState() {
    super.initState();
    milestoneId = widget.milestones.isEmpty
        ? null
        : '${widget.milestones.first['id']}';
  }

  @override
  void dispose() {
    title.dispose();
    date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add roadmap action'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Next action'),
          ),
          if (widget.milestones.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: milestoneId,
              decoration: const InputDecoration(labelText: 'Milestone'),
              items: [
                for (final item in widget.milestones)
                  DropdownMenuItem(
                    value: '${item['id']}',
                    child: Text('${item['title']}'),
                  ),
              ],
              onChanged: (value) => setState(() => milestoneId = value),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: date,
            decoration: const InputDecoration(
              labelText: 'Planned date (optional)',
              hintText: 'YYYY-MM-DD',
            ),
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
          if (title.text.trim().isNotEmpty) {
            Navigator.pop(context, {
              'title': title.text.trim(),
              if (milestoneId != null) 'milestone_id': milestoneId,
              'planned_date': date.text.trim().isEmpty
                  ? null
                  : date.text.trim(),
            });
          }
        },
        child: const Text('Add'),
      ),
    ],
  );
}

class _CheckInDialog extends StatefulWidget {
  const _CheckInDialog({required this.title});
  final String title;
  @override
  State<_CheckInDialog> createState() => _CheckInDialogState();
}

class _CheckInDialogState extends State<_CheckInDialog> {
  String result = 'complete';
  double progress = 100;
  final reason = TextEditingController();
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Check in: ${widget.title}'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: result,
            decoration: const InputDecoration(labelText: 'Result'),
            items: const [
              DropdownMenuItem(value: 'complete', child: Text('Complete')),
              DropdownMenuItem(value: 'partial', child: Text('Partial')),
              DropdownMenuItem(value: 'not_done', child: Text('Not done')),
            ],
            onChanged: (value) => setState(() {
              result = value ?? result;
              if (result == 'complete') progress = 100;
              if (result == 'not_done') progress = 0;
            }),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('Progress'),
              Expanded(
                child: Slider(
                  value: progress,
                  divisions: 20,
                  label: '${progress.round()}%',
                  onChanged: result == 'partial'
                      ? (value) => setState(() => progress = value)
                      : null,
                ),
              ),
              Text('${progress.round()}%'),
            ],
          ),
          TextField(
            controller: reason,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Reason (optional)'),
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
        onPressed: () => Navigator.pop(context, {
          'result': result,
          'progress': progress.round(),
          'reason': reason.text.trim(),
        }),
        child: const Text('Save check-in'),
      ),
    ],
  );
}

class _RecoveryDialog extends StatefulWidget {
  const _RecoveryDialog({required this.items});
  final List<Map<String, dynamic>> items;
  @override
  State<_RecoveryDialog> createState() => _RecoveryDialogState();
}

class _RecoveryDialogState extends State<_RecoveryDialog> {
  String action = 'move_unfinished';
  final date = TextEditingController();
  final splits = TextEditingController();
  String? itemId;
  @override
  void initState() {
    super.initState();
    final choices = widget.items
        .where((item) => item['status'] != 'completed')
        .toList();
    itemId = choices.isEmpty ? null : '${choices.first['id']}';
  }

  @override
  void dispose() {
    date.dispose();
    splits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Recover roadmap'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: action,
            decoration: const InputDecoration(labelText: 'Recovery choice'),
            items: const [
              DropdownMenuItem(
                value: 'move_unfinished',
                child: Text('Move unfinished items forward'),
              ),
              DropdownMenuItem(
                value: 'change_deadline',
                child: Text('Move roadmap deadline'),
              ),
              DropdownMenuItem(
                value: 'split_item',
                child: Text('Split one item'),
              ),
              DropdownMenuItem(value: 'pause', child: Text('Pause roadmap')),
              DropdownMenuItem(value: 'resume', child: Text('Resume roadmap')),
            ],
            onChanged: (value) => setState(() => action = value ?? action),
          ),
          if (action == 'move_unfinished' || action == 'change_deadline') ...[
            const SizedBox(height: 12),
            TextField(
              controller: date,
              decoration: const InputDecoration(
                labelText: 'New date',
                hintText: 'YYYY-MM-DD',
              ),
            ),
          ],
          if (action == 'split_item') ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: itemId,
              decoration: const InputDecoration(labelText: 'Item'),
              items: [
                for (final item in widget.items.where(
                  (item) => item['status'] != 'completed',
                ))
                  DropdownMenuItem(
                    value: '${item['id']}',
                    child: Text('${item['title']}'),
                  ),
              ],
              onChanged: (value) => setState(() => itemId = value),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: splits,
              decoration: const InputDecoration(
                labelText: 'Replacement steps',
                hintText: 'Step one, Step two',
              ),
            ),
          ],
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
          final needsDate =
              action == 'move_unfinished' || action == 'change_deadline';
          final titles = splits.text
              .split(',')
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty)
              .toList();
          if (needsDate && DateTime.tryParse(date.text.trim()) == null) {
            showAppMessage(context, 'Enter a valid date.', isError: true);
            return;
          }
          if (action == 'split_item' && (itemId == null || titles.length < 2)) {
            showAppMessage(
              context,
              'Choose an item and enter at least two steps.',
              isError: true,
            );
            return;
          }
          Navigator.pop(context, {
            'action': action,
            if (needsDate) 'target_date': date.text.trim(),
            if (action == 'split_item') 'item_id': itemId,
            if (action == 'split_item') 'split_titles': titles,
          });
        },
        child: const Text('Apply recovery'),
      ),
    ],
  );
}
