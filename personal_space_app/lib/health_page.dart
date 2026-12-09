import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';
import 'credential_store.dart';

class HealthPage extends StatefulWidget {
  const HealthPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;

  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> {
  late Future<List<Map<String, dynamic>>> _data;
  final _searchController = TextEditingController();
  final _windows = CredentialStore();
  String _searchQuery = '';
  List<Map<String, String>> _medicineShortcuts = [];
  final Set<String> _loggingShortcuts = {};

  String get _shortcutFilePath {
    final appData =
        Platform.environment['APPDATA'] ??
        Platform.environment['XDG_CONFIG_HOME'] ??
        Directory.current.path;
    return '$appData${Platform.pathSeparator}Personal Space${Platform.pathSeparator}medicine_shortcuts.json';
  }

  @override
  void initState() {
    super.initState();
    _data = _loadData();
    widget.dataRevision.addListener(_onDataChanged);
    _loadMedicineShortcuts();
  }

  Future<void> _loadMedicineShortcuts() async {
    try {
      final file = File(_shortcutFilePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString()) as List;
      if (!mounted) return;
      setState(() {
        _medicineShortcuts = decoded
            .whereType<Map>()
            .map(
              (item) => {
                'name': (item['name'] ?? '').toString(),
                'dose': (item['dose'] ?? '').toString(),
              },
            )
            .where((item) => item['name']!.trim().isNotEmpty)
            .toList();
      });
    } on Exception {
      // A missing or unreadable shortcuts file should not block medicine logs.
    }
  }

  Future<void> _saveMedicineShortcuts() async {
    final file = File(_shortcutFilePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(_medicineShortcuts));
  }

  Future<void> _addMedicineShortcut() async {
    final shortcut = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _MedicineShortcutDialog(),
    );
    if (shortcut == null) return;
    setState(() {
      _medicineShortcuts = [
        ..._medicineShortcuts.where(
          (item) =>
              item['name']!.toLowerCase() != shortcut['name']!.toLowerCase(),
        ),
        shortcut,
      ];
    });
    try {
      await _saveMedicineShortcuts();
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _removeMedicineShortcut(Map<String, String> shortcut) async {
    setState(() => _medicineShortcuts.remove(shortcut));
    try {
      await _saveMedicineShortcuts();
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  @override
  void didUpdateWidget(covariant HealthPage oldWidget) {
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

  DateTime? _medicineLogDate(Map<String, dynamic> medicine) {
    final timestampField = medicine['taken_at'] != null
        ? 'taken_at'
        : medicine['scheduled_at'] != null
        ? 'scheduled_at'
        : 'created_at';
    final raw = medicine[timestampField]?.toString();
    if (raw == null || raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;

    // SQLite strips timezone metadata from DateTime columns. Taken doses and
    // created_at values are written in UTC, so interpret a returned naive
    // timestamp as UTC before converting it for display. Scheduled doses are
    // entered as local wall-clock times and should remain local.
    final hasTimezone = RegExp(r'(?:Z|[+-]\d{2}:\d{2})$', caseSensitive: false)
        .hasMatch(raw);
    if (hasTimezone) return parsed.toLocal();
    if (timestampField == 'scheduled_at') return parsed;
    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
      parsed.millisecond,
      parsed.microsecond,
    ).toLocal();
  }

  Future<List<Map<String, dynamic>>> _loadData() async {
    final records = await Future.wait([
      widget.client.list('health-logs'),
      widget.client.list('medicine'),
    ]);
    final logs = [
      ...records[0].map((log) => {...log, 'record_type': 'health'}),
      ...records[1].map(
        (medicine) => {
          ...medicine,
          'metric': medicine['medicine_name'],
          'value': medicine['dose'],
          'unit': '',
          'logged_at': _medicineLogDate(medicine)?.toIso8601String() ??
              medicine['taken_at'] ??
              medicine['scheduled_at'] ??
              medicine['created_at'],
          'record_type': 'medicine',
        },
      ),
    ];
    // Sort by most recent first
    logs.sort((a, b) {
      final bDate = b['logged_at']?.toString() ?? '';
      final aDate = a['logged_at']?.toString() ?? '';
      return bDate.compareTo(aDate);
    });
    return logs;
  }

  String _logDateLabel(String dateKey) {
    final date = DateTime.tryParse(dateKey);
    if (date == null) return dateKey;
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return '${weekdays[date.weekday - 1]} · ${formatDate(dateKey)}';
  }

  Future<void> _logMedicine({
    String initialName = '',
    String initialDose = '',
  }) async {
    try {
      final log = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _MedicineLogDialog(
          initialName: initialName,
          initialDose: initialDose,
        ),
      );
      if (log == null) return;
      final saved = await widget.client.create('medicine', log);
      widget.onDataChanged();
      if (saved['status'] == 'scheduled') {
        try {
          await _scheduleMedicineAlarm(saved);
        } on Exception catch (error) {
          if (mounted) {
            showAppMessage(
              context,
              'Dose saved, but its Windows reminder could not be scheduled: $error',
              isError: true,
            );
          }
          return;
        }
      }
      if (mounted) showAppMessage(context, 'Medicine log saved.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _recordShortcutDose(Map<String, String> shortcut) async {
    final name = shortcut['name']!.trim();
    if (!_loggingShortcuts.add(name)) return;
    if (mounted) setState(() {});
    try {
      final now = DateTime.now().toUtc();
      await widget.client.create('medicine', {
        'medicine_name': name,
        'dose': shortcut['dose']!.trim(),
        'status': 'taken',
        'taken_at': now.toIso8601String(),
      });
      widget.onDataChanged();
      if (mounted) showAppMessage(context, '$name marked as taken.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    } finally {
      _loggingShortcuts.remove(name);
      if (mounted) setState(() {});
    }
  }

  Future<void> _scheduleMedicineAlarm(Map<String, dynamic> medicine) async {
    final at = DateTime.tryParse('${medicine['scheduled_at'] ?? ''}')
        ?.toLocal();
    if (at == null) return;
    await _windows.scheduleReminder(
      id: 'medicine-${medicine['id']}',
      localStart: at,
      recurrence: 'none',
      weekdayBit: 1 << (at.weekday % 7),
    );
  }

  Future<void> _deleteLog(Map<String, dynamic> log) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this log?'),
        content: Text(
          '“${log['metric']}” from ${formatDateTime(log['logged_at'])} will be deleted.',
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
      if (log['record_type'] == 'medicine' && log['status'] == 'scheduled') {
        try {
          await _windows.cancelReminder('medicine-${log['id']}');
        } on Exception {
          // Remove the dose record even if its Windows alarm is already gone.
        }
      }
      final resource = log['record_type'] == 'medicine'
          ? 'medicine'
          : 'health-logs';
      await widget.client.delete(resource, '${log['id']}');
      widget.onDataChanged();
      if (mounted) {
        showAppMessage(
          context,
          log['record_type'] == 'medicine'
              ? 'Medicine log deleted.'
              : 'Health log deleted.',
        );
      }
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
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

        final today = DateUtils.dateOnly(DateTime.now());
        final weekStart = today.subtract(const Duration(days: 6));
        // Health is a medication tracker. Keep other historical health records
        // in storage, but do not surface symptom logging here.
        final medicineLogs = snapshot.data!
            .where((log) => log['record_type'] == 'medicine')
            .toList();
        final summaryLogs = medicineLogs.where((log) {
          final date = DateTime.tryParse('${log['logged_at'] ?? ''}')
              ?.toLocal();
          return date != null &&
              !DateUtils.dateOnly(date).isBefore(weekStart) &&
              !DateUtils.dateOnly(date).isAfter(today);
        }).toList();
        var logs = medicineLogs;
        if (_searchQuery.isNotEmpty) {
          final query = _searchQuery.toLowerCase();
          logs = logs.where((log) {
            final metric = log['metric']?.toString().toLowerCase() ?? '';
            final notes = log['notes']?.toString().toLowerCase() ?? '';
            return metric.contains(query) || notes.contains(query);
          }).toList();
        }

        return PageBody(
          padding: kPagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Health & Wellbeing',
                subtitle: 'Keep your medication routine clear and your doses recorded.',
                action: FilledButton.icon(
                  onPressed: _logMedicine,
                  icon: const Icon(Icons.add),
                  label: const Text('Add custom dose'),
                ),
              ),
              const SizedBox(height: 12),

              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    labelText: 'Search medicines and notes',
                    prefixIcon: Icon(Icons.search_rounded),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                ),
              ),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      'My medicine shortcuts',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _addMedicineShortcut,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add shortcut'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_medicineShortcuts.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Add your own medicines here for one-tap dose logging.',
                    style: TextStyle(color: appMuted),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final shortcut in _medicineShortcuts)
                        SizedBox(
                          width: 270,
                          child: Material(
                            color: appPanel,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: const BorderSide(color: appBorder),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap:
                                  _loggingShortcuts.contains(shortcut['name'])
                                  ? null
                                  : () => _recordShortcutDose(shortcut),
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  12,
                                  6,
                                  12,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: appGreen.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        _loggingShortcuts.contains(
                                              shortcut['name'],
                                            )
                                            ? Icons.hourglass_top_rounded
                                            : Icons.medication_rounded,
                                        color: appGreen,
                                        size: 21,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          shortcut['name']!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: appText,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          shortcut['dose']!.trim().isEmpty
                                              ? 'Tap to mark taken'
                                              : '${shortcut['dose']} · tap to log',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: appMuted,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    PopupMenuButton<String>(
                                      tooltip: 'Shortcut options',
                                      onSelected: (value) {
                                        if (value == 'remove') {
                                          _removeMedicineShortcut(shortcut);
                                        }
                                      },
                                      itemBuilder: (context) => const [
                                        PopupMenuItem(
                                          value: 'remove',
                                          child: Text('Remove shortcut'),
                                        ),
                                      ],
                                      icon: const Icon(Icons.more_vert_rounded),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 700;
                  final takenCount = summaryLogs
                      .where((log) => log['status'] == 'taken')
                      .length;
                  final missedCount = summaryLogs
                      .where((log) => log['status'] == 'missed')
                      .length;
                  final medicineCount = summaryLogs
                      .map((log) => log['medicine_name']?.toString())
                      .whereType<String>()
                      .toSet()
                      .length;
                  final m1 = MetricCard(
                    label: 'Doses taken · 7 days',
                    value: '$takenCount',
                    icon: Icons.check_circle_outline,
                    color: appGreen,
                  );
                  final m2 = MetricCard(
                    label: 'Missed · 7 days',
                    value: '$missedCount',
                    icon: Icons.alarm_off_outlined,
                    color: appPurple,
                  );
                  final m3 = MetricCard(
                    label: 'Medicines tracked',
                    value: '$medicineCount',
                    icon: Icons.medication_outlined,
                    color: appCyan,
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isWide)
                        Row(
                          children: [
                            m1,
                            const SizedBox(width: 12),
                            m2,
                            const SizedBox(width: 12),
                            m3,
                          ],
                        )
                      else
                        Column(
                          children: [
                            Row(children: [m1, const SizedBox(width: 12), m2]),
                            const SizedBox(height: 12),
                            Row(children: [m3]),
                          ],
                        ),
                      const SizedBox(height: 16),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              if (logs.isEmpty)
                const Panel(
                  child: EmptyState(
                    icon: Icons.favorite_border_rounded,
                    title: 'No health history',
                    message: 'Add a medicine and log each dose to build your history.',
                  ),
                )
              else
                Builder(
                  builder: (context) {
                    final groupedLogs = <String, List<Map<String, dynamic>>>{};
                    for (final log in logs) {
                      final dtStr = log['logged_at']?.toString() ?? '';
                      final dt = DateTime.tryParse(dtStr)?.toLocal();
                      final dateKey = dt != null
                          ? '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'
                          : 'Unknown Date';
                      (groupedLogs[dateKey] ??= []).add(log);
                    }
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final group in groupedLogs.entries) ...[
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 24,
                                  bottom: 10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _logDateLabel(group.key),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: appPanelLight,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: appBorder),
                                      ),
                                      child: Text(
                                        '${group.value.length} ${group.value.length == 1 ? 'dose' : 'doses'}',
                                        style: const TextStyle(
                                          color: appMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Panel(
                                padding: 10,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (final log in group.value)
                                      _HealthCard(
                                        log: log,
                                        onDelete: () => _deleteLog(log),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        );
                      },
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

class _MedicineShortcutDialog extends StatefulWidget {
  const _MedicineShortcutDialog();

  @override
  State<_MedicineShortcutDialog> createState() =>
      _MedicineShortcutDialogState();
}

class _MedicineShortcutDialogState extends State<_MedicineShortcutDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _dose = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add a medicine shortcut'),
    content: Form(
      key: _formKey,
      child: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Medicine name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a medicine name'
                  : null,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dose,
              decoration: const InputDecoration(
                labelText: 'Usual dose (optional)',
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
            'name': _name.text.trim(),
            'dose': _dose.text.trim(),
          });
        },
        child: const Text('Add shortcut'),
      ),
    ],
  );
}

class _MedicineLogDialog extends StatefulWidget {
  const _MedicineLogDialog({this.initialName = '', this.initialDose = ''});

  final String initialName;
  final String initialDose;

  @override
  State<_MedicineLogDialog> createState() => _MedicineLogDialogState();
}

class _MedicineLogDialogState extends State<_MedicineLogDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _dose = TextEditingController();
  final _notes = TextEditingController();
  String _status = 'taken';
  DateTime _scheduledAt = DateTime.now();

  Future<void> _pickScheduledAt() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null) return;
    setState(
      () => _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _name.text = widget.initialName;
    _dose.text = widget.initialDose;
  }

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Log medicine taken'),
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
              decoration: const InputDecoration(labelText: 'Medicine name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter the medicine name'
                  : null,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dose,
              decoration: const InputDecoration(
                labelText: 'Dose (optional, e.g. 1 tablet)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Dose status'),
              items: const [
                DropdownMenuItem(value: 'taken', child: Text('Taken')),
                DropdownMenuItem(value: 'missed', child: Text('Missed')),
                DropdownMenuItem(
                  value: 'scheduled',
                  child: Text('Schedule a dose'),
                ),
              ],
              onChanged: (value) => setState(() => _status = value ?? 'taken'),
            ),
            if (_status == 'scheduled') ...[
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined, color: appCyan),
                title: const Text('Dose time'),
                subtitle: Text(formatDateTime(_scheduledAt.toIso8601String())),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickScheduledAt,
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
          final now = DateTime.now();
          Navigator.pop(context, {
            'medicine_name': _name.text.trim(),
            'dose': _dose.text.trim(),
            'status': _status,
            'scheduled_at': (_status == 'scheduled' ? _scheduledAt : now)
                .toUtc()
                .toIso8601String(),
            if (_status == 'taken') 'taken_at': now.toUtc().toIso8601String(),
            'notes': _notes.text.trim(),
          });
        },
        child: const Text('Save medicine log'),
      ),
    ],
  );
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.log, required this.onDelete});

  final Map<String, dynamic> log;
  final VoidCallback onDelete;

  Color _colorForMetric(String metric) {
    if (log['record_type'] == 'medicine') return Colors.orangeAccent;
    if (metric.toLowerCase().contains('sleep')) return appPurple;
    if (metric.toLowerCase().contains('medicine') ||
        metric.toLowerCase().contains('pill')) {
      return Colors.orangeAccent;
    }
    if (metric.toLowerCase().contains('workout') ||
        metric.toLowerCase().contains('exercise')) {
      return appGreen;
    }
    return appCyan;
  }

  IconData _iconForMetric(String metric) {
    if (log['record_type'] == 'medicine') {
      return Icons.medical_services_outlined;
    }
    if (metric.toLowerCase().contains('sleep')) return Icons.bedtime_outlined;
    if (metric.toLowerCase().contains('medicine') ||
        metric.toLowerCase().contains('pill')) {
      return Icons.medical_services_outlined;
    }
    if (metric.toLowerCase().contains('workout') ||
        metric.toLowerCase().contains('exercise')) {
      return Icons.fitness_center_outlined;
    }
    return Icons.favorite_outline;
  }

  @override
  Widget build(BuildContext context) {
    final metric = log['metric']?.toString() ?? 'Log';
    final value = log['value']?.toString().trim() ?? '';
    final notes = log['notes']?.toString() ?? '';
    final loggedAt = log['logged_at']?.toString() ?? '';
    final status = log['status']?.toString() ?? 'taken';
    final color = _colorForMetric(metric);
    final statusColor = status == 'missed'
        ? appRed
        : status == 'scheduled'
        ? appCyan
        : appGreen;
    final statusLabel = status == 'missed'
        ? 'Missed'
        : status == 'scheduled'
        ? 'Scheduled'
        : 'Taken';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: appPanelLight,
        border: Border.all(color: appBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_iconForMetric(metric), color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  metric,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                if (value.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Dose · $value',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    notes,
                    style: const TextStyle(color: appMuted, fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (loggedAt.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  formatDateTime(loggedAt).split('·').last.trim(),
                  style: const TextStyle(color: appMuted, fontSize: 10),
                ),
              ],
            ],
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Delete medicine log',
            onPressed: onDelete,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.delete_outline_rounded, color: appMuted),
          ),
        ],
      ),
    );
  }
}

class _HealthLogDialog extends StatefulWidget {
  const _HealthLogDialog({this.initialPreset = 'custom'});
  final String initialPreset;
  @override
  State<_HealthLogDialog> createState() => _HealthLogDialogState();
}

class _HealthLogDialogState extends State<_HealthLogDialog> {
  final _formKey = GlobalKey<FormState>();
  final _metric = TextEditingController();
  final _value = TextEditingController();
  final _unit = TextEditingController();
  final _notes = TextEditingController();
  DateTime _loggedAt = DateTime.now();

  late String _preset = widget.initialPreset;

  @override
  void initState() {
    super.initState();
    final values = switch (_preset) {
      'sleep' => ('Sleep Duration', 'hours'),
      'workout' => ('Workout', 'minutes'),
      'water' => ('Water Intake', 'liters'),
      'mood' => ('Mood', '1-10'),
      'energy' => ('Energy', '1-10'),
      'caffeine' => ('Caffeine Intake', 'mg'),
      'wheezing' => ('Wheezing', 'severity (1–4)'),
      'allergy' => ('Allergy', 'severity (1–4)'),
      'cold' => ('Cold symptoms', 'severity (1–4)'),
      'nasal_blockage' => ('Nasal blockage', 'severity (1–4)'),
      _ => ('', ''),
    };
    _metric.text = values.$1;
    _unit.text = values.$2;
    if (values.$2 == 'severity (1–4)') _value.text = '2';
  }

  @override
  void dispose() {
    _metric.dispose();
    _value.dispose();
    _unit.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _applyPreset(String preset) {
    setState(() {
      _preset = preset;
      if (preset == 'sleep') {
        _metric.text = 'Sleep Duration';
        _unit.text = 'hours';
      } else if (preset == 'workout') {
        _metric.text = 'Workout';
        _unit.text = 'minutes';
      } else if (preset == 'water') {
        _metric.text = 'Water Intake';
        _unit.text = 'liters';
      } else if (preset == 'mood' || preset == 'energy') {
        _metric.text = preset == 'mood' ? 'Mood' : 'Energy';
        _unit.text = '1-10';
      } else if (preset == 'caffeine') {
        _metric.text = 'Caffeine Intake';
        _unit.text = 'mg';
      } else if (preset == 'wheezing' ||
          preset == 'allergy' ||
          preset == 'cold' ||
          preset == 'nasal_blockage') {
        _metric.text = switch (preset) {
          'wheezing' => 'Wheezing',
          'allergy' => 'Allergy',
          'cold' => 'Cold symptoms',
          _ => 'Nasal blockage',
        };
        _unit.text = 'severity (1–4)';
        _value.text = '2';
      } else {
        _metric.text = '';
        _unit.text = '';
        _value.clear();
      }
    });
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _loggedAt,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1),
    );
    if (selected != null) setState(() => _loggedAt = selected);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _preset == 'custom' ? 'Log a health detail' : 'Log ${_metric.text}',
      ),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 400,
          child: ListView(
            shrinkWrap: true,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Sleep'),
                    selected: _preset == 'sleep',
                    onSelected: (val) => val ? _applyPreset('sleep') : null,
                  ),
                  ChoiceChip(
                    label: const Text('Workout'),
                    selected: _preset == 'workout',
                    onSelected: (val) => val ? _applyPreset('workout') : null,
                  ),
                  ChoiceChip(
                    label: const Text('Water'),
                    selected: _preset == 'water',
                    onSelected: (val) => val ? _applyPreset('water') : null,
                  ),
                  ChoiceChip(
                    label: const Text('Mood'),
                    selected: _preset == 'mood',
                    onSelected: (val) => val ? _applyPreset('mood') : null,
                  ),
                  ChoiceChip(
                    label: const Text('Energy'),
                    selected: _preset == 'energy',
                    onSelected: (val) => val ? _applyPreset('energy') : null,
                  ),
                  ChoiceChip(
                    label: const Text('Caffeine'),
                    selected: _preset == 'caffeine',
                    onSelected: (val) => val ? _applyPreset('caffeine') : null,
                  ),
                  for (final symptom in const {
                    'wheezing': 'Wheezing',
                    'allergy': 'Allergy',
                    'cold': 'Cold',
                    'nasal_blockage': 'Nasal block',
                  }.entries)
                    ChoiceChip(
                      label: Text(symptom.value),
                      selected: _preset == symptom.key,
                      onSelected: (val) =>
                          val ? _applyPreset(symptom.key) : null,
                    ),
                  ChoiceChip(
                    label: const Text('Custom'),
                    selected: _preset == 'custom',
                    onSelected: (val) => val ? _applyPreset('custom') : null,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _metric,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'What are you logging?',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a metric'
                    : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _value,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: _unit.text == 'severity (1–4)'
                            ? 'Severity (1–4)'
                            : 'Value (optional)',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final parsed = double.tryParse(value.trim());
                        if (parsed == null) return 'Enter a number';
                        if (_unit.text == 'severity (1–4)' &&
                            (!parsed.isFinite ||
                                parsed < 1 ||
                                parsed > 4 ||
                                parsed % 1 != 0)) {
                          return 'Use a whole number from 1 to 4';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _unit,
                      decoration: const InputDecoration(
                        labelText: 'Unit (optional)',
                      ),
                    ),
                  ),
                ],
              ),
              if (_unit.text == 'severity (1–4)') ...[
                const SizedBox(height: 6),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '1 mild · 2 moderate · 3 severe · 4 very severe',
                    style: TextStyle(color: appMuted, fontSize: 11),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Log Date',
                  isDense: true,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(formatDateTime(_loggedAt.toIso8601String())),
                    ),
                    IconButton(
                      tooltip: 'Change date',
                      onPressed: _selectDate,
                      icon: const Icon(Icons.calendar_month_rounded),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: _unit.text == 'severity (1–4)'
                      ? 'Possible trigger or note (optional)'
                      : 'Notes / Symptoms',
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

            final valText = _value.text.trim();
            final numVal = valText.isEmpty ? null : double.parse(valText);

            final payload = <String, dynamic>{
              'metric': _metric.text.trim(),
              'logged_at': _loggedAt.toUtc().toIso8601String(),
            };
            if (numVal != null) payload['value'] = numVal;
            if (_unit.text.trim().isNotEmpty) {
              payload['unit'] = _unit.text.trim();
            }
            if (_notes.text.trim().isNotEmpty) {
              payload['notes'] = _notes.text.trim();
            }
            Navigator.pop(context, payload);
          },
          child: const Text('Log'),
        ),
      ],
    );
  }
}
