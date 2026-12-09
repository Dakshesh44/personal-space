import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';
import 'focus_mode_page.dart';

DateTime? _calendarDate(Object? value) {
  final raw = value?.toString().trim() ?? '';
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
  if (match == null) return null;
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  if (year == null || month == null || day == null) return null;
  final result = DateTime(year, month, day);
  return result.year == year && result.month == month && result.day == day
      ? result
      : null;
}

String _formatExamDate(Object? value) {
  final raw = value?.toString().trim() ?? '';
  final date = _calendarDate(raw);
  if (date == null) return raw;
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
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
  final timeMatch = RegExp(r'T(\d{2}):(\d{2})').firstMatch(raw);
  var time = '';
  if (timeMatch != null) {
    final hour = int.parse(timeMatch.group(1)!);
    final minute = timeMatch.group(2)!;
    time =
        ' · ${(hour % 12 == 0 ? 12 : hour % 12)}:$minute ${hour < 12 ? 'AM' : 'PM'}';
  }
  return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}, ${date.year}$time';
}

String _cleanTopicTitle(String value) => value
    .replaceFirst(RegExp(r'^\s*(?:(?:\d+[.)\-:]\s*)|(?:[-*•]\s*))+'), '')
    .trim();

class ExamsPage extends StatefulWidget {
  const ExamsPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> {
  late Future<List<Map<String, dynamic>>> _data;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  Map<String, dynamic>? _activeExam;

  @override
  void initState() {
    super.initState();
    _data = _loadData();
    widget.dataRevision.addListener(_onDataChanged);
  }

  @override
  void didUpdateWidget(covariant ExamsPage oldWidget) {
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
  void _refresh() {
    setState(() {
      _data = _loadData();
    });
  }

  Future<List<Map<String, dynamic>>> _loadData() async {
    final exams = await widget.client.list('exams');
    final topics = await Future.wait(
      exams.map((exam) async {
        try {
          return await widget.client.listTopics('${exam['id']}');
        } on Exception {
          return <Map<String, dynamic>>[];
        }
      }),
    );
    return [
      for (var index = 0; index < exams.length; index++)
        {...exams[index], 'topics': topics[index]},
    ];
  }

  Future<void> _createExam() async {
    final exam = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _ExamDialog(),
    );
    if (exam == null) return;
    try {
      await widget.client.create('exams', exam);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Exam saved.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _deleteExam(Map<String, dynamic> exam) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this exam?'),
        content: Text(
          '“${exam['title']}” and all its topics will be permanently deleted.',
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
      await widget.client.delete('exams', '${exam['id']}');
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Exam deleted.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _editExam(Map<String, dynamic> exam) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ExamDialog(exam: exam),
    );
    if (values == null) return;
    try {
      await widget.client.update('exams', '${exam['id']}', values);
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Exam updated.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _openExamTopics(Map<String, dynamic> exam) async {
    if ((int.tryParse('${exam['unit_count'] ?? 0}') ?? 0) == 0) {
      final count = await showDialog<int>(
        context: context,
        builder: (_) => const _UnitCountDialog(),
      );
      if (count == null || !mounted) return;
      try {
        exam = {
          ...exam,
          ...await widget.client.update('exams', '${exam['id']}', {
            'unit_count': count,
          }),
        };
      } catch (e) {
        if (mounted) showAppMessage(context, e.toString(), isError: true);
        return;
      }
    }
    if (mounted) setState(() => _activeExam = exam);
  }

  Future<void> _startExamFocus(Map<String, dynamic> exam) async {
    final topics = exam['topics'] as List<Map<String, dynamic>>? ?? const [];
    String? selectedTopic;
    if (topics.isNotEmpty) {
      selectedTopic = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('What will you study?'),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('Review the whole subject'),
                  onTap: () => Navigator.pop(context, ''),
                ),
                for (final topic in topics)
                  ListTile(
                    leading: const Icon(Icons.topic_outlined),
                    title: Text(topic['title']?.toString() ?? 'Topic'),
                    subtitle: Text(
                      topic['status']?.toString().replaceAll('_', ' ') ??
                          'Not started',
                    ),
                    onTap: () => Navigator.pop(
                      context,
                      topic['title']?.toString() ?? '',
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
          ],
        ),
      );
      if (selectedTopic == null || !mounted) return;
    }
    final examName = exam['subject']?.toString().trim().isNotEmpty == true
        ? exam['subject'].toString()
        : (exam['title']?.toString() ?? 'Revision');
    final focusLabel = selectedTopic == null || selectedTopic.isEmpty
        ? examName
        : '$examName · $selectedTopic';
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) => _FocusDurationDialog(examTitle: focusLabel),
    );
    if (minutes == null || !mounted) return;

    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FocusModePage(
          client: widget.client,
          subject: 'Exam: $focusLabel',
          countdown: true,
          minutes: minutes,
        ),
      ),
    );
    if (saved == true) {
      widget.onDataChanged();
      if (mounted) showAppMessage(context, 'Exam focus session saved.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_activeExam != null) {
      return _SyllabusWorkspace(
        client: widget.client,
        exam: _activeExam!,
        onDataChanged: widget.onDataChanged,
        onBack: () => setState(() => _activeExam = null),
      );
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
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

        var exams = snapshot.data!;
        if (_searchQuery.isNotEmpty) {
          final query = _searchQuery.toLowerCase();
          exams = exams.where((exam) {
            final title = exam['title']?.toString().toLowerCase() ?? '';
            final notes = exam['notes']?.toString().toLowerCase() ?? '';
            final subject = exam['subject']?.toString().toLowerCase() ?? '';
            return title.contains(query) ||
                notes.contains(query) ||
                subject.contains(query);
          }).toList();
        }
        exams.sort((a, b) {
          final today = DateUtils.dateOnly(DateTime.now());
          final first = _calendarDate(a['date']);
          final second = _calendarDate(b['date']);
          final firstUpcoming =
              first != null && !DateUtils.dateOnly(first).isBefore(today);
          final secondUpcoming =
              second != null && !DateUtils.dateOnly(second).isBefore(today);
          if (firstUpcoming != secondUpcoming) return firstUpcoming ? -1 : 1;
          if (first == null || second == null) return first == null ? 1 : -1;
          return firstUpcoming
              ? first.compareTo(second)
              : second.compareTo(first);
        });

        return PageBody(
          padding: kPagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Exams',
                subtitle: 'Track your upcoming exams and study topics.',
                action: FilledButton.icon(
                  onPressed: _createExam,
                  icon: const Icon(Icons.add),
                  label: const Text('New exam'),
                ),
              ),

              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    labelText: 'Search exams',
                    prefixIcon: Icon(Icons.search_rounded),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                ),
              ),

              if (exams.isEmpty)
                const Panel(
                  child: EmptyState(
                    icon: Icons.school_outlined,
                    title: 'No exams found',
                    message: 'Add an exam to start tracking your revision.',
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 1020
                        ? 3
                        : constraints.maxWidth >= 640
                        ? 2
                        : 1;
                    final cardWidth =
                        (constraints.maxWidth - (columns - 1) * 14) / columns;
                    return Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (final exam in exams)
                          SizedBox(
                            width: cardWidth,
                            child: _ExamCard(
                              exam: exam,
                              onDelete: () => _deleteExam(exam),
                              onEdit: () => _editExam(exam),
                              onManageTopics: () => _openExamTopics(exam),
                              onFocus: () => _startExamFocus(exam),
                            ),
                          ),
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

class _UnitCountDialog extends StatefulWidget {
  const _UnitCountDialog();
  @override
  State<_UnitCountDialog> createState() => _UnitCountDialogState();
}

class _UnitCountDialogState extends State<_UnitCountDialog> {
  final controller = TextEditingController(text: '1');
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('How many units?'),
    content: TextField(
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'Number of syllabus units'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final n = int.tryParse(controller.text);
          if (n != null && n > 0 && n <= 100) Navigator.pop(context, n);
        },
        child: const Text('Create units'),
      ),
    ],
  );
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.exam,
    required this.onDelete,
    required this.onEdit,
    required this.onManageTopics,
    required this.onFocus,
  });

  final Map<String, dynamic> exam;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final VoidCallback onManageTopics;
  final VoidCallback onFocus;

  @override
  Widget build(BuildContext context) {
    final notes = exam['notes']?.toString() ?? '';
    final date = exam['date']?.toString();
    final topics = exam['topics'] as List<Map<String, dynamic>>? ?? [];
    final examDate = _calendarDate(date);
    final today = DateUtils.dateOnly(DateTime.now());
    final daysAway = examDate == null
        ? null
        : DateUtils.dateOnly(examDate).difference(today).inDays;
    final completed = topics
        .where((t) => t['status'] == 'completed' || t['is_completed'] == true)
        .length;
    final inProgress = topics.where((t) => t['status'] == 'in_progress').length;
    final revised = topics.where((t) => t['status'] == 'revised').length;
    final confidence = topics.isEmpty
        ? 0
        : (topics.fold<int>(
                    0,
                    (sum, topic) =>
                        sum +
                        (int.tryParse('${topic['confidence_level'] ?? 0}') ??
                            0),
                  ) /
                  topics.length)
              .round();
    final progress = topics.isEmpty ? 0.0 : completed / topics.length;

    return InkWell(
      onTap: onManageTopics,
      borderRadius: BorderRadius.circular(appRadiusLg),
      child: Panel(
        padding: 12,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    exam['title']?.toString() ?? 'Untitled Exam',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  tooltip: 'Options',
                  onSelected: (val) {
                    if (val == 'edit') onEdit();
                    if (val == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            if (date != null && date.isNotEmpty) ...[
              Text(
                daysAway == null
                    ? _formatExamDate(date)
                    : daysAway == 0
                    ? 'Today · ${_formatExamDate(date)}'
                    : daysAway > 0
                    ? 'In $daysAway days · ${_formatExamDate(date)}'
                    : 'Exam passed · ${daysAway.abs()} days ago · ${_formatExamDate(date)}',
                style: const TextStyle(
                  color: appCyan,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ],
            if ('${exam['subject'] ?? ''}'.trim().isNotEmpty ||
                '${exam['target_score'] ?? ''}'.trim().isNotEmpty)
              Wrap(
                spacing: 6,
                children: [
                  if ('${exam['subject'] ?? ''}'.trim().isNotEmpty)
                    Chip(label: Text('${exam['subject']}')),
                  if ('${exam['target_score'] ?? ''}'.trim().isNotEmpty)
                    Chip(
                      avatar: const Icon(Icons.flag_outlined, size: 16),
                      label: Text('Target ${exam['target_score']}'),
                    ),
                ],
              ),
            if (notes.isNotEmpty) ...[
              Text(
                notes,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: appMuted, fontSize: 11),
              ),
              const SizedBox(height: 8),
            ],
            if (topics.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ExamProgressPill(
                    label: 'Syllabus',
                    value: '${(progress * 100).round()}%',
                    detail: '$completed of ${topics.length} complete',
                    color: appCyan,
                  ),
                  _ExamProgressPill(
                    label: 'Revision',
                    value: '$revised/${topics.length}',
                    detail: 'topics revised',
                    color: appPurple,
                  ),
                  _ExamProgressPill(
                    label: 'Confidence',
                    value: '$confidence%',
                    detail: 'average rating',
                    color: appGreen,
                  ),
                ],
              ),
              const Divider(height: 18),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$inProgress topics in progress',
                        style: const TextStyle(color: appMuted, fontSize: 11),
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: appBorder,
                        color: progress == 1.0 ? appGreen : appPurple,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: onFocus,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.timer_outlined, size: 15),
                      label: const Text(
                        'Focus',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamProgressPill extends StatelessWidget {
  const _ExamProgressPill({
    required this.label,
    required this.value,
    required this.detail,
    required this.color,
  });
  final String label;
  final String value;
  final String detail;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 110),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(appRadius),
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: appText,
          ),
        ),
        Text(detail, style: const TextStyle(color: appMuted, fontSize: 10)),
      ],
    ),
  );
}

class _FocusDurationDialog extends StatelessWidget {
  const _FocusDurationDialog({required this.examTitle});

  final String examTitle;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Start exam focus'),
    content: Text('Choose a focus duration for $examTitle.'),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      for (final minutes in [25, 50, 90])
        FilledButton.tonal(
          onPressed: () => Navigator.pop(context, minutes),
          child: Text('$minutes min'),
        ),
    ],
  );
}

class _ExamDialog extends StatefulWidget {
  const _ExamDialog({this.exam});
  final Map<String, dynamic>? exam;
  @override
  State<_ExamDialog> createState() => _ExamDialogState();
}

class _ExamDialogState extends State<_ExamDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _subject = TextEditingController();
  final _targetScore = TextEditingController();
  final _notes = TextEditingController();
  final _date = TextEditingController();
  final _unitCount = TextEditingController(text: '1');

  @override
  void initState() {
    super.initState();
    if (widget.exam != null) {
      _title.text = widget.exam!['title']?.toString() ?? '';
      _subject.text = widget.exam!['subject']?.toString() ?? '';
      _targetScore.text = widget.exam!['target_score']?.toString() ?? '';
      _notes.text = widget.exam!['notes']?.toString() ?? '';
      _date.text = widget.exam!['date']?.toString() ?? '';
      _unitCount.text = '${widget.exam!['unit_count'] ?? 1}';
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _targetScore.dispose();
    _notes.dispose();
    _date.dispose();
    _unitCount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.exam == null ? 'Add Exam' : 'Edit Exam'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 400,
          child: ListView(
            shrinkWrap: true,
            children: [
              TextFormField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Exam Title'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a title'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _date,
                decoration: InputDecoration(
                  labelText: 'Exam date',
                  hintText: 'e.g. 2026-11-15',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today_rounded),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate:
                            _calendarDate(_date.text) ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        _date.text =
                            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                      }
                    },
                  ),
                ),
                validator: (value) =>
                    value == null ||
                        value.trim().isEmpty ||
                        _calendarDate(value) != null
                    ? null
                    : 'Use a valid date like 2026-10-31',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _subject,
                decoration: const InputDecoration(
                  labelText: 'Subject or course',
                ),
              ),
              if (widget.exam == null) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _unitCount,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Number of syllabus units',
                  ),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    return n == null || n < 1 || n > 100
                        ? 'Enter 1 to 100 units'
                        : null;
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _targetScore,
                decoration: const InputDecoration(
                  labelText: 'Target score (optional)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Notes / syllabus',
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
              'title': _title.text.trim(),
              if (widget.exam == null)
                'unit_count': int.tryParse(_unitCount.text) ?? 1,
              'subject': _subject.text.trim(),
              'target_score': _targetScore.text.trim(),
              'notes': _notes.text.trim(),
              'date': _date.text.trim().isEmpty
                  ? null
                  : '${_calendarDate(_date.text)!.toIso8601String().substring(0, 10)}T12:00:00',
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SyllabusWorkspace extends StatefulWidget {
  const _SyllabusWorkspace({
    required this.client,
    required this.exam,
    required this.onDataChanged,
    required this.onBack,
  });
  final BackendClient client;
  final Map<String, dynamic> exam;
  final VoidCallback onDataChanged;
  final VoidCallback onBack;
  @override
  State<_SyllabusWorkspace> createState() => _SyllabusWorkspaceState();
}

class _SyllabusWorkspaceState extends State<_SyllabusWorkspace> {
  final _topicController = TextEditingController();
  int _filter = 0;
  int _selectedUnit = 1;
  bool _showTopicComposer = false;
  final Set<int> _collapsed = {};
  final Set<String> _expandedTopicIds = {};
  bool _loading = false;
  late List<Map<String, dynamic>> _topics = [
    ...(widget.exam['topics'] as List<Map<String, dynamic>>? ?? const []),
  ];

  Future<void> _addTopic() async {
    final lines = _topicController.text
        .split(RegExp(r'[\r\n]+'))
        .map(_cleanTopicTitle)
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    setState(() => _loading = true);
    try {
      final added = <Map<String, dynamic>>[];
      for (var i = 0; i < lines.length; i++) {
        added.add(
          await widget.client.createTopic('${widget.exam['id']}', {
            'title': lines[i],
            'unit_index': _selectedUnit,
            'position':
                _topics
                    .where(
                      (t) =>
                          (int.tryParse('${t['unit_index'] ?? 1}') ?? 1) ==
                          _selectedUnit,
                    )
                    .length +
                i,
          }),
        );
      }
      _topicController.clear();
      if (mounted) {
        setState(() {
          _topics.addAll(added);
          _showTopicComposer = false;
        });
      }
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editTitle(Map<String, dynamic> topic) async {
    final c = TextEditingController(text: '${topic['title'] ?? ''}');
    final value = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Edit topic'),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    if (value == null || value.isEmpty) return;
    final updated = await widget.client.updateTopic('${topic['id']}', {
      'title': value,
    });
    if (mounted) {
      setState(
        () => _topics = _topics
            .map((t) => t['id'] == topic['id'] ? updated : t)
            .toList(),
      );
    }
    widget.onDataChanged();
  }

  Future<void> _patch(
    Map<String, dynamic> topic,
    Map<String, dynamic> values,
  ) async {
    try {
      final updated = await widget.client.updateTopic('${topic['id']}', values);
      if (mounted) {
        setState(
          () => _topics = _topics
              .map((t) => t['id'] == topic['id'] ? updated : t)
              .toList(),
        );
      }
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, e.toString(), isError: true);
    }
  }

  Future<void> _setTopicStatus(
    Map<String, dynamic> topic,
    String status,
  ) async {
    setState(() => _loading = true);
    try {
      final updated = await widget.client.updateTopic('${topic['id']}', {
        'status': status,
      });
      if (mounted) {
        setState(
          () => _topics = _topics
              .map((item) => item['id'] == topic['id'] ? updated : item)
              .toList(),
        );
      }
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteTopic(String topicId) async {
    setState(() => _loading = true);
    try {
      await widget.client.deleteTopic(topicId);
      if (mounted) {
        setState(() => _topics.removeWhere((topic) => topic['id'] == topicId));
      }
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppMessage(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _topicController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unitCount = int.tryParse('${widget.exam['unit_count'] ?? 1}') ?? 1;
    final topics = _topics.where((t) {
      return switch (_filter) {
        1 =>
          t['importance'] == 'important' || t['importance'] == 'very_important',
        2 => t['difficult'] == true,
        3 => t['status'] == 'completed',
        4 => t['status'] != 'completed',
        5 => t['revision_needed'] == true,
        _ => true,
      };
    }).toList();
    final completed = _topics.where((t) => t['status'] == 'completed').length;
    final screen = MediaQuery.sizeOf(context);
    final maxUnitTopics = List<int>.generate(unitCount, (i) => i + 1)
        .map(
          (unit) => _topics
              .where(
                (t) => (int.tryParse('${t['unit_index'] ?? 1}') ?? 1) == unit,
              )
              .length,
        )
        .fold<int>(0, (maxCount, count) => count > maxCount ? count : maxCount);
    final maxBoardHeight = screen.height - 100 < 360
        ? 360.0
        : screen.height - 100;
    final hasExpandedTopic = _expandedTopicIds.isNotEmpty;
    final boardHeight =
        (maxUnitTopics * 56.0 + 140.0 + (hasExpandedTopic ? 320.0 : 0.0)).clamp(
          360.0,
          maxBoardHeight,
        );
    return PageBody(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Exams'),
              ),
              const Spacer(),
              Text(
                '${widget.exam['subject'] ?? ''}',
                style: const TextStyle(color: appMuted),
              ),
            ],
          ),
          SectionHeader(
            title: '${widget.exam['title'] ?? 'Exam'} · Syllabus',
            subtitle:
                'Study across all $unitCount units. Your changes save as you work.',
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final columnWidth =
                  ((constraints.maxWidth - (unitCount - 1) * 10) / unitCount)
                      .clamp(190.0, double.infinity)
                      .toDouble();
              return SizedBox(
                height: boardHeight,
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < 6; i++) ...[
                          if (i > 0) const SizedBox(width: 4),
                          ChoiceChip(
                            label: Text(
                              [
                                'All',
                                'Important',
                                'Difficult',
                                'Completed',
                                'Pending',
                                'Revision',
                              ][i],
                            ),
                            selected: _filter == i,
                            onSelected: (_) => setState(() => _filter = i),
                          ),
                        ],
                        const Spacer(),
                        Text(
                          'Overall ${_topics.isEmpty ? 0 : (completed * 100 / _topics.length).round()}% · $completed/${_topics.length}',
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: () => setState(() {
                            _showTopicComposer = !_showTopicComposer;
                            _selectedUnit = _selectedUnit.clamp(1, unitCount);
                          }),
                          icon: Icon(
                            _showTopicComposer ? Icons.close : Icons.add,
                            size: 18,
                          ),
                          label: Text(
                            _showTopicComposer ? 'Cancel' : 'Add topics',
                          ),
                        ),
                      ],
                    ),
                    if (_showTopicComposer) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          DropdownButton<int>(
                            value: _selectedUnit.clamp(1, unitCount),
                            items: [
                              for (var i = 1; i <= unitCount; i++)
                                DropdownMenuItem(
                                  value: i,
                                  child: Text('Unit $i'),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedUnit = v ?? 1),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _topicController,
                              autofocus: true,
                              minLines: 1,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'Paste topics, one per line',
                                isDense: true,
                              ),
                              onSubmitted: (_) => _addTopic(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: _loading ? null : _addTopic,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var unit = 1; unit <= unitCount; unit++)
                                    _buildUnit(unit, topics, columnWidth),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildUnit(
    int unit,
    List<Map<String, dynamic>> visible,
    double columnWidth,
  ) {
    final rows =
        visible
            .where(
              (t) => (int.tryParse('${t['unit_index'] ?? 1}') ?? 1) == unit,
            )
            .toList()
          ..sort(
            (a, b) => (int.tryParse('${a['position'] ?? 0}') ?? 0).compareTo(
              int.tryParse('${b['position'] ?? 0}') ?? 0,
            ),
          );
    final unitTopics = _topics
        .where((t) => (int.tryParse('${t['unit_index'] ?? 1}') ?? 1) == unit)
        .toList();
    final done = unitTopics.where((t) => t['status'] == 'completed').length;
    return Container(
      width: columnWidth,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: appPanel,
        border: Border.all(color: appBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          ListTile(
            dense: true,
            title: Text(
              'Unit $unit',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '$done/${unitTopics.length} complete · ${unitTopics.isEmpty ? 0 : (done * 100 / unitTopics.length).round()}%',
            ),
            trailing: IconButton(
              icon: Icon(
                _collapsed.contains(unit)
                    ? Icons.expand_more
                    : Icons.expand_less,
              ),
              onPressed: () => setState(
                () => _collapsed.contains(unit)
                    ? _collapsed.remove(unit)
                    : _collapsed.add(unit),
              ),
            ),
          ),
          if (!_collapsed.contains(unit))
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final topic = rows[index];
                  return _UnitTopicCard(
                    key: ValueKey(topic['id']),
                    topic: topic,
                    index: index,
                    onImportance: (v) => _patch(topic, {'importance': v}),
                    onDifficult: (v) => _patch(topic, {'difficult': v}),
                    onRevision: (v) => _patch(topic, {'revision_needed': v}),
                    onStatus: (v) => _setTopicStatus(topic, v),
                    expanded: _expandedTopicIds.contains('${topic['id']}'),
                    onExpandedChanged: (expanded) => setState(() {
                      if (expanded) {
                        _expandedTopicIds.add('${topic['id']}');
                      } else {
                        _expandedTopicIds.remove('${topic['id']}');
                      }
                    }),
                    onMove: (delta) =>
                        _moveTopic(unit, '${topic['id']}', delta),
                    onEdit: () => _editTitle(topic),
                    onDelete: () => _deleteTopic('${topic['id']}'),
                    onNotes: (v) => _patch(topic, {'personal_notes': v}),
                  );
                },
              ),
            ),
          if (!_collapsed.contains(unit))
            Padding(
              padding: const EdgeInsets.all(8),
              child: OutlinedButton.icon(
                onPressed: () => setState(() {
                  _selectedUnit = unit;
                  _showTopicComposer = true;
                }),
                icon: const Icon(Icons.add),
                label: const Text('Add topics'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _moveTopic(int unit, String topicId, int delta) async {
    final ordered =
        _topics
            .where(
              (t) => (int.tryParse('${t['unit_index'] ?? 1}') ?? 1) == unit,
            )
            .toList()
          ..sort(
            (a, b) => (int.tryParse('${a['position'] ?? 0}') ?? 0).compareTo(
              int.tryParse('${b['position'] ?? 0}') ?? 0,
            ),
          );
    final from = ordered.indexWhere((t) => t['id'] == topicId);
    final to = from + delta;
    if (from < 0 || to < 0 || to >= ordered.length) return;
    final moved = ordered.removeAt(from);
    ordered.insert(to, moved);
    try {
      final updates = <String, Map<String, dynamic>>{};
      for (var index = 0; index < ordered.length; index++) {
        updates['${ordered[index]['id']}'] = await widget.client.updateTopic(
          '${ordered[index]['id']}',
          {'position': index},
        );
      }
      if (mounted) {
        setState(
          () => _topics = _topics
              .map((topic) => updates['${topic['id']}'] ?? topic)
              .toList(),
        );
      }
      widget.onDataChanged();
    } catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }
}

class _TopicActionsButton extends StatelessWidget {
  const _TopicActionsButton({
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onEdit,
    required this.onDelete,
  });

  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  Future<void> _openMenu(BuildContext context) async {
    final button = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final topLeft = button.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = button.localToGlobal(
      button.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    final rect = Rect.fromPoints(topLeft, bottomRight);
    final selection = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
      items: const [
        PopupMenuItem(value: 'move_up', child: Text('Move up')),
        PopupMenuItem(value: 'move_down', child: Text('Move down')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'edit', child: Text('Edit topic')),
        PopupMenuItem(value: 'delete', child: Text('Delete topic')),
      ],
    );
    switch (selection) {
      case 'move_up':
        onMoveUp();
      case 'move_down':
        onMoveDown();
      case 'edit':
        onEdit();
      case 'delete':
        onDelete();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (buttonContext) => Tooltip(
      message: 'Topic options',
      child: Semantics(
        button: true,
        label: 'Topic options',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => _openMenu(buttonContext),
            child: const SizedBox(
              width: 30,
              height: 30,
              child: Center(
                child: CustomPaint(
                  size: Size(4, 18),
                  painter: _VerticalDotsPainter(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _VerticalDotsPainter extends CustomPainter {
  const _VerticalDotsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = appMuted;
    for (var index = 0; index < 3; index++) {
      canvas.drawCircle(Offset(size.width / 2, 3 + index * 6), 1.6, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalDotsPainter oldDelegate) => false;
}

class _UnitTopicCard extends StatefulWidget {
  const _UnitTopicCard({
    super.key,
    required this.topic,
    required this.index,
    required this.onImportance,
    required this.onDifficult,
    required this.onRevision,
    required this.onStatus,
    required this.expanded,
    required this.onExpandedChanged,
    required this.onMove,
    required this.onEdit,
    required this.onDelete,
    required this.onNotes,
  });
  final Map<String, dynamic> topic;
  final int index;
  final VoidCallback onEdit, onDelete;
  final ValueChanged<String> onImportance;
  final ValueChanged<bool> onDifficult, onRevision;
  final ValueChanged<String> onStatus;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;
  final ValueChanged<int> onMove;
  final ValueChanged<String> onNotes;
  @override
  State<_UnitTopicCard> createState() => _UnitTopicCardState();
}

class _UnitTopicCardState extends State<_UnitTopicCard> {
  Timer? _noteSaveTimer;
  bool _noteDirty = false;
  late final TextEditingController note = TextEditingController(
    text: '${widget.topic['personal_notes'] ?? ''}',
  );
  @override
  void dispose() {
    _noteSaveTimer?.cancel();
    if (_noteDirty) widget.onNotes(note.text);
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.topic;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 3, 1, 3),
            child: Row(
              children: [
                Text(
                  '${widget.index + 1}.',
                  style: const TextStyle(color: appMuted, fontSize: 12),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.circle, size: 7, color: appPurple),
                const SizedBox(width: 7),
                Expanded(
                  child: InkWell(
                    onTap: () => widget.onExpandedChanged(!widget.expanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text(
                        _cleanTopicTitle('${t['title'] ?? ''}'),
                        style: const TextStyle(fontSize: 13, height: 1.2),
                      ),
                    ),
                  ),
                ),
                _TopicActionsButton(
                  onMoveUp: () => widget.onMove(-1),
                  onMoveDown: () => widget.onMove(1),
                  onEdit: widget.onEdit,
                  onDelete: widget.onDelete,
                ),
                IconButton(
                  tooltip: widget.expanded
                      ? 'Hide topic options'
                      : 'Show topic options',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 30,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => widget.onExpandedChanged(!widget.expanded),
                  icon: Icon(
                    widget.expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: appMuted,
                  ),
                ),
              ],
            ),
          ),
          if (widget.expanded)
            Container(
              margin: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: appPanelLight,
                border: Border.all(color: appBorder),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'IMPORTANCE',
                    style: TextStyle(
                      color: appMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 5),
                  PopupMenuButton<String>(
                    tooltip: 'Choose importance',
                    onSelected: widget.onImportance,
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'very_important',
                        child: Text('Very Important'),
                      ),
                      PopupMenuItem(
                        value: 'important',
                        child: Text('Important'),
                      ),
                      PopupMenuItem(value: 'normal', child: Text('Normal')),
                    ],
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: appPanel,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: appBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            t['importance'] == 'very_important'
                                ? Icons.priority_high_rounded
                                : Icons.flag_outlined,
                            size: 15,
                            color: t['importance'] == 'very_important'
                                ? appCoral
                                : appPurple,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              t['importance'] == 'very_important'
                                  ? 'Very Important'
                                  : t['importance'] == 'important'
                                  ? 'Important'
                                  : 'Normal',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const Icon(Icons.expand_more, size: 16),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  _option(
                    'Difficult',
                    t['difficult'] == true,
                    widget.onDifficult,
                  ),
                  _option(
                    t['status'] == 'completed' ? 'Completed' : 'Not completed',
                    t['status'] == 'completed',
                    (v) => widget.onStatus(v ? 'completed' : 'not_started'),
                  ),
                  _option(
                    'Revision Needed',
                    t['revision_needed'] == true,
                    widget.onRevision,
                  ),
                  const SizedBox(height: 5),
                  TextField(
                    controller: note,
                    maxLines: 2,
                    minLines: 1,
                    decoration: const InputDecoration(
                      labelText: 'Personal notes',
                      isDense: true,
                    ),
                    onSubmitted: (value) {
                      _noteDirty = false;
                      widget.onNotes(value);
                    },
                    onChanged: (value) {
                      _noteDirty = true;
                      _noteSaveTimer?.cancel();
                      _noteSaveTimer = Timer(
                        const Duration(milliseconds: 600),
                        () {
                          _noteDirty = false;
                          widget.onNotes(value);
                        },
                      );
                    },
                    onEditingComplete: () {
                      _noteDirty = false;
                      _noteSaveTimer?.cancel();
                      widget.onNotes(note.text);
                      FocusScope.of(context).unfocus();
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _option(String label, bool checked, ValueChanged<bool> onChanged) =>
      InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => onChanged(!checked),
        child: SizedBox(
          height: 31,
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Checkbox(
                  value: checked,
                  onChanged: (value) => onChanged(value ?? false),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
}
