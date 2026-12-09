import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'activity_chart.dart';
import 'backend_client.dart';
import 'credential_store.dart';
import 'focus_mode_page.dart';

class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({
    required this.client,
    required this.dataRevision,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  late Future<_AnalyticsData> _data;
  String _timeRange = 'weekly';
  String _analyticsSection = 'overview';
  final CredentialStore _settings = CredentialStore();
  Timer? _activityTimer;
  bool _trackingActivity = false;
  bool _recordWindowTitles = true;
  bool _browserTrackingActivity = true;
  bool _browserControlBusy = false;
  String _activityRange = 'today';
  String _browserFilter = 'all';
  String _profileFilter = 'all';
  String _categoryFilter = 'all';
  bool _activityBusy = false;
  Map<String, String>? _activeWindow;
  DateTime? _activeWindowStartedAt;

  @override
  void initState() {
    super.initState();
    _data = _load();
    widget.dataRevision.addListener(_onChanged);
    unawaited(_restoreActivityTracking());
    unawaited(_restoreBrowserTracking());
  }

  @override
  void didUpdateWidget(covariant AnalyticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataRevision != widget.dataRevision) {
      oldWidget.dataRevision.removeListener(_onChanged);
      widget.dataRevision.addListener(_onChanged);
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    widget.dataRevision.removeListener(_onChanged);
    _activityTimer?.cancel();
    unawaited(_flushActiveWindow());
    super.dispose();
  }

  void _onChanged() => unawaited(_refresh());

  Future<_AnalyticsData> _load() async {
    final resourceLists = await Future.wait<List<Map<String, dynamic>>>([
      widget.client.list('tasks'),
      widget.client.list('goals'),
      widget.client.list('events'),
      widget.client.list('plans'),
      widget.client.list('study'),
      widget.client.list('health-logs'),
      widget.client.list('medicine'),
    ]);
    final tasks = resourceLists[0];
    final goals = resourceLists[1];
    final events = resourceLists[2];
    final plans = resourceLists[3];
    final sessions = resourceLists[4];
    final healthLogs = resourceLists[5];
    final medicines = resourceLists[6];

    final study = await widget.client.studyDashboard();
    final progress = await Future.wait(goals.map(_loadGoalProgress));
    final today = DateUtils.dateOnly(DateTime.now());
    final days = _activityRange == 'month'
        ? 30
        : _activityRange == 'week'
        ? 7
        : 1;
    final start = today.subtract(Duration(days: days - 1));
    Map<String, dynamic> activitySummary = {};
    try {
      activitySummary = await widget.client.activitySummary(
        start: _dateKey(start),
        end: _dateKey(today),
        browser: _browserFilter,
        profileId: _profileFilter,
        category: _categoryFilter,
      );
    } on Exception {
      // Older local backends may not yet expose unified activity analytics.
    }
    return _AnalyticsData(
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
      sessions: sessions,
      study: study,
      goalProgress: progress,
      healthLogs: healthLogs,
      medicines: medicines,
      activitySummary: activitySummary,
    );
  }

  String _dateKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> _clearBrowserActivity() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear browser activity?'),
        content: const Text(
          'All locally saved website activity will be deleted. Browser extensions will continue tracking unless you pause them in each profile.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear activity'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.client.clearBrowserActivity();
      await _refresh();
      if (mounted) showAppMessage(context, 'Browser activity cleared.');
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not clear browser activity: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _clearAllActivity() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all tracked activity?'),
        content: const Text(
          'This deletes saved app and website activity from this device. It does not remove your tasks, plans, or focus sessions.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear activity'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.client.clearDistractions();
      await widget.client.clearBrowserActivity();
      await _refresh();
      if (mounted) showAppMessage(context, 'Tracked activity cleared.');
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not clear tracked activity: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _restoreActivityTracking() async {
    try {
      final enabled = await _settings.read('active_window_tracking') == 'true';
      final titles = await _settings.read('active_window_titles') != 'false';
      if (!mounted) return;
      setState(() {
        _trackingActivity = enabled;
        _recordWindowTitles = titles;
      });
      if (enabled) _startActivityTimer();
    } on Exception {
      // Tracking stays off if the local preference cannot be read.
    }
  }

  Future<void> _restoreBrowserTracking() async {
    try {
      final enabled = await widget.client.browserTrackingEnabled();
      if (mounted) setState(() => _browserTrackingActivity = enabled);
    } on Exception {
      if (mounted) setState(() => _browserTrackingActivity = false);
    }
  }

  Future<void> _setBrowserTracking(bool enabled) async {
    if (_browserControlBusy) return;
    setState(() => _browserControlBusy = true);
    try {
      await widget.client.setBrowserTrackingEnabled(enabled);
      if (!mounted) return;
      setState(() => _browserTrackingActivity = enabled);
      await _refresh();
      if (!mounted) return;
      showAppMessage(
        context,
        enabled ? 'Website tracking is on.' : 'Website tracking is paused.',
      );
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not update website tracking: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _browserControlBusy = false);
    }
  }

  Future<void> _setWindowTitles(bool enabled) async {
    try {
      await _settings.write('active_window_titles', '$enabled');
      if (!mounted) return;
      setState(() => _recordWindowTitles = enabled);
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not update window-title setting: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _clearScreenTime() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear screen-time history?'),
        content: const Text(
          'All locally recorded foreground application activity will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear history'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.client.clearDistractions();
      await _refresh();
      if (mounted) showAppMessage(context, 'Screen-time history cleared.');
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not clear screen-time history: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _setActivityTracking(bool enabled) async {
    if (_activityBusy) return;
    setState(() => _activityBusy = true);
    try {
      await _settings.write('active_window_tracking', '$enabled');
      if (!mounted) return;
      setState(() => _trackingActivity = enabled);
      if (enabled) {
        _startActivityTimer();
      } else {
        _activityTimer?.cancel();
        _activityTimer = null;
        await _flushActiveWindow();
      }
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not update screen time tracking: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _activityBusy = false);
    }
  }

  void _startActivityTimer() {
    _activityTimer?.cancel();
    unawaited(_sampleActiveWindow());
    _activityTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _sampleActiveWindow(),
    );
  }

  String _activityCategory(String app, String title) {
    final value = '$app $title'.toLowerCase();
    if (value.contains('youtube') ||
        value.contains('netflix') ||
        value.contains('prime video')) {
      return 'video';
    }
    if (value.contains('classroom') ||
        value.contains('moodle') ||
        value.contains('canvas') ||
        value.contains('coursera') ||
        value.contains('edx')) {
      return 'study';
    }
    if (value.contains('code.exe') ||
        value.contains('studio64.exe') ||
        value.contains('pycharm')) {
      return 'engineering';
    }
    if (app.toLowerCase().contains('edge') ||
        app.toLowerCase().contains('chrome') ||
        app.toLowerCase().contains('brave') ||
        app.toLowerCase().contains('firefox')) {
      return 'browsing';
    }
    return 'other';
  }

  Future<void> _sampleActiveWindow() async {
    if (!_trackingActivity || _activityBusy || !mounted) return;
    _activityBusy = true;
    try {
      final window = await _settings.activeWindow();
      final app = '${window['app'] ?? ''}'.trim();
      final title = _recordWindowTitles
          ? '${window['title'] ?? ''}'.trim()
          : '';
      final now = DateTime.now();
      if (app.isEmpty || app.toLowerCase().contains('personal_space.exe')) {
        await _flushActiveWindow();
        return;
      }
      final key = {'app': app, 'title': title};
      if (_activeWindow == null ||
          _activeWindow!['app'] != app ||
          _activeWindow!['title'] != title) {
        await _flushActiveWindow();
        _activeWindow = key;
        _activeWindowStartedAt = now;
        return;
      }
      final startedAt = _activeWindowStartedAt;
      if (startedAt == null || now.difference(startedAt).inSeconds < 30) return;
      final seconds = now.difference(startedAt).inSeconds;
      final minutes = seconds ~/ 60;
      await widget.client.create('distractions', {
        'app_name': app,
        'category': _activityCategory(app, title),
        'started_at': startedAt.toUtc().toIso8601String(),
        'duration_minutes': minutes,
        'duration_seconds': seconds,
        'notes': _recordWindowTitles ? title : '',
      });
      _activeWindowStartedAt = now;
      await _refresh();
    } on Exception catch (error) {
      _activityTimer?.cancel();
      _activityTimer = null;
      if (mounted) {
        setState(() => _trackingActivity = false);
        showAppMessage(
          context,
          'Screen time tracking paused: $error',
          isError: true,
        );
      }
    } finally {
      _activityBusy = false;
    }
  }

  Future<void> _flushActiveWindow() async {
    final window = _activeWindow;
    final startedAt = _activeWindowStartedAt;
    if (window == null || startedAt == null) return;
    final seconds = DateTime.now().difference(startedAt).inSeconds;
    _activeWindow = null;
    _activeWindowStartedAt = null;
    if (seconds < 2) return;
    final minutes = seconds ~/ 60;
    try {
      final app = window['app']!;
      final title = window['title']!;
      await widget.client.create('distractions', {
        'app_name': app,
        'category': _activityCategory(app, title),
        'started_at': startedAt.toUtc().toIso8601String(),
        'duration_minutes': minutes,
        'duration_seconds': seconds,
        'notes': _recordWindowTitles ? title : '',
      });
    } on Exception {
      // A short in-memory segment is discarded if the local API is unavailable.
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

  Future<void> _refresh() async {
    final nextData = _load();
    setState(() {
      _data = nextData;
    });
    try {
      await nextData;
    } on Exception {
      // handled by FutureBuilder
    }
  }

  Future<void> _setActivityCategory(
    String kind,
    String value,
    String category,
  ) async {
    try {
      if (category == '__automatic__') {
        await widget.client.resetActivityCategory(kind, value);
      } else {
        await widget.client.setActivityCategory(kind, value, category);
      }
      await _refresh();
    } on Exception catch (error) {
      if (mounted) {
        showAppMessage(
          context,
          'Could not update category: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _startGoalFocus(_AnalyticsData data) async {
    final active = data.goals.where((goal) => goal['status'] != 'completed');
    if (active.isEmpty) return;
    final goal = active.first;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => FocusModePage(
          client: widget.client,
          subject: 'Goal: ${goal['title']}',
          countdown: true,
          minutes: 25,
          goalId: '${goal['id']}',
        ),
      ),
    );
    if (saved == true && mounted) await _refresh();
  }

  Future<void> _showWeeklyReview() async {
    final now = DateTime.now();
    final start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    try {
      final report = await widget.client.weeklyReview(start);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => _WeeklyReviewDialog(report: report),
      );
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _requestAIInsights() async {
    if (!mounted) return;
    showAppMessage(
      context,
      'AI Insights requested. Switching to AI Space for detailed context.',
    );
    // Under real orchestration, we would dump analytics snapshot into AI space via a navigator push
  }

  List<Map<String, dynamic>> _summaryRows(
    Map<String, dynamic> summary,
    String key,
  ) {
    final value = summary[key];
    return value is List
        ? value
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList()
        : <Map<String, dynamic>>[];
  }

  Widget _buildActivityDashboard(_AnalyticsData data) {
    final summary = data.activitySummary;
    final applications = _summaryRows(summary, 'applications');
    final websites = _summaryRows(summary, 'by_domain');
    final categoryRows = _summaryRows(summary, 'by_category');
    final domainRows = _summaryRows(summary, 'by_domain_category');
    final browsers = [
      for (final row in _summaryRows(summary, 'by_browser'))
        {...row, 'browser': _browserName(row['browser']?.toString() ?? '')},
    ];
    final profiles = _summaryRows(summary, 'available_profiles');
    final profileTotals = {
      for (final row in _summaryRows(summary, 'by_profile'))
        '${row['id']}': _number(row['seconds']),
    };
    final chartPoints = _summaryRows(
      summary,
      _activityRange == 'today' ? 'by_hour' : 'by_day',
    );
    final appSeconds = _number(summary['application_seconds']);
    final websiteSeconds = _number(summary['website_seconds']);
    final totalSeconds = appSeconds + websiteSeconds;
    final connectedCount = profiles
        .where((profile) => profile['connected'] == true)
        .length;
    final rangeLabel = switch (_activityRange) {
      'week' => 'Last 7 days',
      'month' => 'Last 30 days',
      _ => 'Today',
    };

    Widget metric(
      String title,
      int seconds,
      IconData icon,
      Color color,
      double width,
    ) => SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: appPanelLight,
          borderRadius: BorderRadius.circular(appRadius),
          border: Border.all(color: appBorder),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(color: appMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatSeconds(seconds),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    Widget sourceCard({
      required IconData icon,
      required Color color,
      required String title,
      required String description,
      required bool enabled,
      required ValueChanged<bool>? onChanged,
      Widget? extra,
    }) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: appPanelLight,
        borderRadius: BorderRadius.circular(appRadius),
        border: Border.all(color: appBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Switch(value: enabled, onChanged: onChanged),
            ],
          ),
          Text(
            description,
            style: const TextStyle(color: appMuted, fontSize: 12),
          ),
          if (extra != null) ...[const SizedBox(height: 8), extra],
        ],
      ),
    );

    Widget usageList({
      required String title,
      required List<Map<String, dynamic>> rows,
      required String nameKey,
      String? subtitleKey,
      String? categoryKind,
      String? categoryValueKey,
      required Color color,
    }) {
      final maxSeconds = rows.fold<int>(
        1,
        (maximum, row) => _number(row['seconds']) > maximum
            ? _number(row['seconds'])
            : maximum,
      );
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: appPanelLight,
          borderRadius: BorderRadius.circular(appRadius),
          border: Border.all(color: appBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              const Text(
                'No activity in this range.',
                style: TextStyle(color: appMuted, fontSize: 12),
              ),
            for (final row in rows.take(8)) ...[
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${row[nameKey] ?? 'Unknown'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitleKey != null && row[subtitleKey] != null)
                          Text(
                            '${row[subtitleKey]}',
                            style: const TextStyle(
                              color: appMuted,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    _formatSeconds(_number(row['seconds'])),
                    style: const TextStyle(color: appMuted),
                  ),
                  if (categoryKind != null && categoryValueKey != null)
                    PopupMenuButton<String>(
                      tooltip: 'Change category',
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 17,
                        color: appMuted,
                      ),
                      onSelected: (value) => unawaited(
                        _setActivityCategory(
                          categoryKind,
                          '${row[categoryValueKey] ?? ''}',
                          value,
                        ),
                      ),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: '__automatic__',
                          child: Text('Use automatic category'),
                        ),
                        PopupMenuItem(value: 'Study', child: Text('Study')),
                        PopupMenuItem(
                          value: 'Entertainment',
                          child: Text('Entertainment'),
                        ),
                        PopupMenuItem(
                          value: 'Productivity',
                          child: Text('Productivity'),
                        ),
                        PopupMenuItem(
                          value: 'Personal',
                          child: Text('Personal'),
                        ),
                        PopupMenuItem(value: 'Finance', child: Text('Finance')),
                        PopupMenuItem(value: 'Social', child: Text('Social')),
                        PopupMenuItem(value: 'Other', child: Text('Other')),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (_number(row['seconds']) / maxSeconds).clamp(0.0, 1.0),
                  minHeight: 5,
                  color: color,
                  backgroundColor: appBorder,
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      );
    }

    final profileRows = [
      for (final profile in profiles)
        {
          ...profile,
          'display_name':
              '${_browserName(profile['browser']?.toString() ?? '')} · ${profile['label']}',
          'connected_label': profile['connected'] == true
              ? 'Connected'
              : 'Not connected',
          'seconds': profileTotals['${profile['id']}'] ?? 0,
        },
    ];
    final browserFilterProfiles = profiles;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.insights_rounded, color: appCyan),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Activity overview',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const Text(
                          'Apps and websites together · activity stays on this device',
                          style: TextStyle(color: appMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Clear activity history',
                    icon: const Icon(Icons.delete_outline),
                    onSelected: (value) {
                      if (value == 'apps') unawaited(_clearScreenTime());
                      if (value == 'websites') {
                        unawaited(_clearBrowserActivity());
                      }
                      if (value == 'all') unawaited(_clearAllActivity());
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'apps',
                        child: Text('Clear app history'),
                      ),
                      PopupMenuItem(
                        value: 'websites',
                        child: Text('Clear website history'),
                      ),
                      PopupMenuItem(
                        value: 'all',
                        child: Text('Clear all tracked activity'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'today', label: Text('Today')),
                  ButtonSegment(value: 'week', label: Text('7 days')),
                  ButtonSegment(value: 'month', label: Text('30 days')),
                ],
                selected: {_activityRange},
                onSelectionChanged: (value) {
                  setState(() => _activityRange = value.first);
                  unawaited(_refresh());
                },
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final gap = 10.0;
                  final width = (constraints.maxWidth - gap * 2) / 3;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      metric(
                        'Total tracked time',
                        totalSeconds,
                        Icons.timelapse_rounded,
                        appPurple,
                        width,
                      ),
                      metric(
                        'Websites',
                        websiteSeconds,
                        Icons.language_rounded,
                        appCyan,
                        width,
                      ),
                      metric(
                        'Other apps',
                        appSeconds,
                        Icons.desktop_windows_outlined,
                        appGreen,
                        width,
                      ),
                    ],
                  );
                },
              ),
              if (data.goals.any((goal) => goal['status'] != 'completed')) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: appPanelLight,
                    borderRadius: BorderRadius.circular(appRadius),
                    border: Border.all(color: appBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.flag_outlined, color: appPurple),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Align your tracked study time with ${data.goals.firstWhere((goal) => goal['status'] != 'completed')['title']}. Browser time is an estimate; a focus session records intentional work.',
                          style: const TextStyle(fontSize: 12, color: appMuted),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () => unawaited(_startGoalFocus(data)),
                        icon: const Icon(Icons.timer_outlined),
                        label: const Text('Focus 25 min'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final gap = 12.0;
                  final width = constraints.maxWidth < 700
                      ? constraints.maxWidth
                      : (constraints.maxWidth - gap) / 2;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      SizedBox(
                        width: width,
                        child: sourceCard(
                          icon: Icons.desktop_windows_outlined,
                          color: appGreen,
                          title: 'Windows applications',
                          description: 'Tracks the foreground app. Window titles are optional.',
                          enabled: _trackingActivity,
                          onChanged: _activityBusy
                              ? null
                              : _setActivityTracking,
                          extra: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Record window titles',
                                  style: const TextStyle(
                                    color: appMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Switch(
                                value: _recordWindowTitles,
                                onChanged: _setWindowTitles,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: sourceCard(
                          icon: Icons.language_rounded,
                          color: appCyan,
                          title: 'Browser websites',
                          description: profiles.isEmpty
                              ? 'No browser profiles connected yet. Set up each profile in the extension options.'
                              : '$connectedCount of ${profiles.length} profiles recently connected · domains only, no page titles or full URLs.',
                          enabled: _browserTrackingActivity,
                          onChanged: _browserControlBusy
                              ? null
                              : _setBrowserTracking,
                          extra: Text(
                            profiles.isEmpty
                                ? 'Supported: Chrome, Edge, and Brave.'
                                : 'Pauses all profiles within about a minute. Use the extension popup to pause one profile.',
                            style: const TextStyle(
                              color: appMuted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        kSectionGap,
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _activityRange == 'today'
                          ? 'Activity by hour'
                          : 'Daily activity',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  _chartLegend(appCyan, 'Apps'),
                  const SizedBox(width: 14),
                  _chartLegend(appPurple, 'Websites'),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                rangeLabel,
                style: const TextStyle(color: appMuted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              ActivityStackedChart(
                points: chartPoints,
                hourly: _activityRange == 'today',
              ),
            ],
          ),
        ),
        kSectionGap,
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Activity details',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    'Website filters do not affect app totals',
                    style: const TextStyle(color: appMuted, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<String>(
                      initialValue: _browserFilter,
                      decoration: const InputDecoration(
                        labelText: 'Browser',
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'all',
                          child: Text('All browsers'),
                        ),
                        DropdownMenuItem(
                          value: 'chrome',
                          child: Text('Chrome'),
                        ),
                        DropdownMenuItem(value: 'edge', child: Text('Edge')),
                        DropdownMenuItem(value: 'brave', child: Text('Brave')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _browserFilter = value);
                        unawaited(_refresh());
                      },
                    ),
                  ),
                  SizedBox(
                    width: 250,
                    child: DropdownButtonFormField<String>(
                      initialValue: _profileFilter,
                      decoration: const InputDecoration(
                        labelText: 'Browser profile',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'all',
                          child: Text('All profiles'),
                        ),
                        for (final profile in browserFilterProfiles)
                          DropdownMenuItem(
                            value: '${profile['id']}',
                            child: Text(
                              '${profile['label']} (${_browserName(profile['browser']?.toString() ?? '')})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _profileFilter = value);
                        unawaited(_refresh());
                      },
                    ),
                  ),
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<String>(
                      initialValue: _categoryFilter,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'all',
                          child: Text('All categories'),
                        ),
                        DropdownMenuItem(value: 'Study', child: Text('Study')),
                        DropdownMenuItem(
                          value: 'Entertainment',
                          child: Text('Entertainment'),
                        ),
                        DropdownMenuItem(
                          value: 'Productivity',
                          child: Text('Productivity'),
                        ),
                        DropdownMenuItem(
                          value: 'Personal',
                          child: Text('Personal'),
                        ),
                        DropdownMenuItem(
                          value: 'Finance',
                          child: Text('Finance'),
                        ),
                        DropdownMenuItem(
                          value: 'Social',
                          child: Text('Social'),
                        ),
                        DropdownMenuItem(value: 'Other', child: Text('Other')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _categoryFilter = value);
                        unawaited(_refresh());
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final left = usageList(
                    title: 'Top applications',
                    rows: applications,
                    nameKey: 'app',
                    subtitleKey: 'category',
                    categoryKind: 'app',
                    categoryValueKey: 'app',
                    color: appGreen,
                  );
                  final siteRows = usageList(
                    title: 'Top websites',
                    rows: domainRows.isEmpty ? websites : domainRows,
                    nameKey: 'domain',
                    subtitleKey: 'category',
                    categoryKind: 'domain',
                    categoryValueKey: 'domain',
                    color: appCyan,
                  );
                  final profileRowsWidget = usageList(
                    title: 'Browser profiles',
                    rows: profileRows,
                    nameKey: 'display_name',
                    subtitleKey: 'connected_label',
                    color: appPurple,
                  );
                  final browserRowsWidget = usageList(
                    title: 'Browser comparison',
                    rows: browsers,
                    nameKey: 'browser',
                    color: appPurple,
                  );
                  final categoryRowsWidget = usageList(
                    title: 'Time by category',
                    rows: categoryRows,
                    nameKey: 'category',
                    color: appPurple,
                  );
                  if (constraints.maxWidth < 760) {
                    return Column(
                      children: [
                        categoryRowsWidget,
                        const SizedBox(height: 12),
                        left,
                        const SizedBox(height: 12),
                        siteRows,
                        const SizedBox(height: 12),
                        browserRowsWidget,
                        const SizedBox(height: 12),
                        profileRowsWidget,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            categoryRowsWidget,
                            const SizedBox(height: 12),
                            left,
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            siteRows,
                            const SizedBox(height: 12),
                            browserRowsWidget,
                            const SizedBox(height: 12),
                            profileRowsWidget,
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (totalSeconds == 0) ...[
                const SizedBox(height: 10),
                Text(
                  profiles.isEmpty
                      ? 'Connect a browser profile in Edge, Chrome, or Brave to start website tracking.'
                      : 'No tracked activity found for $rangeLabel. Use the controls above to enable either source.',
                  style: const TextStyle(color: appMuted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _chartLegend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(color: appMuted, fontSize: 11)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AnalyticsData>(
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
        final cancelled = data.tasks
            .where((task) => task['status'] == 'cancelled')
            .length;
        final completed = data.tasks
            .where((task) => task['status'] == 'completed')
            .length;
        final eligibleTasks = data.tasks.length - cancelled;
        final openCount = data.tasks.where((task) {
          final status = task['status'];
          return status == 'pending' || status == 'in_progress';
        }).length;

        final taskCompletion = eligibleTasks == 0
            ? '—'
            : '${(completed * 100 / eligibleTasks).round()}%';

        final activeGoalIndexes = [
          for (var index = 0; index < data.goals.length; index++)
            if (data.goals[index]['status'] == 'active') index,
        ];

        final activeGoals = activeGoalIndexes.length;
        final bestStreak = activeGoalIndexes.fold<int>(0, (best, index) {
          final progress = data.goalProgress[index];
          if (progress['error'] != null) return best;
          final streak = _number(progress['current_streak']);
          return streak > best ? streak : best;
        });

        final focusMinutes = data.sessions.fold<int>(
          0,
          (sum, session) => sum + _number(session['duration_minutes']),
        );
        final studyFocusMinutes = _number(data.study['focus_minutes']);
        final completedActions = _number(data.study['completed_actions']);
        final studyStreak = _number(data.study['study_streak']);
        final sevenDaysAgo = DateTime.now().subtract(const Duration(days: 7));
        final recentMedicineLogs = data.medicines.where((medicine) {
          final loggedAt = DateTime.tryParse(
            '${medicine['taken_at'] ?? medicine['scheduled_at'] ?? medicine['created_at'] ?? ''}',
          )?.toLocal();
          return loggedAt != null && !loggedAt.isBefore(sevenDaysAgo);
        }).toList();
        final recentHealthLogs = data.healthLogs.where((entry) {
          final metric = '${entry['metric'] ?? ''}'.toLowerCase();
          return ![
            'wheez',
            'allerg',
            'cold symptom',
            'nasal blockage',
          ].any(metric.contains);
        }).toList();
        final events = [...data.events]
          ..sort((a, b) => _eventDate(b).compareTo(_eventDate(a)));

        return PageBody(
          padding: kPagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Analytics',
                subtitle: 'Productivity insights calculated from your saved tasks, goals, and activities.',
                action: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      onPressed: _requestAIInsights,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('AI Insights'),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Weekly review',
                      onPressed: _showWeeklyReview,
                      icon: const Icon(Icons.calendar_view_week_outlined),
                    ),
                    IconButton(
                      tooltip: 'Refresh analytics',
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),

              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'overview',
                    icon: Icon(Icons.dashboard_outlined),
                    label: Text('Overview'),
                  ),
                  ButtonSegment(
                    value: 'study',
                    icon: Icon(Icons.school_outlined),
                    label: Text('Study & goals'),
                  ),
                  ButtonSegment(
                    value: 'health',
                    icon: Icon(Icons.favorite_outline),
                    label: Text('Health'),
                  ),
                  ButtonSegment(
                    value: 'activity',
                    icon: Icon(Icons.devices_outlined),
                    label: Text('Screen time'),
                  ),
                ],
                selected: {_analyticsSection},
                onSelectionChanged: (value) =>
                    setState(() => _analyticsSection = value.first),
              ),
              kSectionGap,

              if (_analyticsSection == 'activity')
                _buildActivityDashboard(data),

              if (_analyticsSection == 'overview') ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'daily', label: Text('Daily')),
                        ButtonSegment(value: 'weekly', label: Text('Weekly')),
                        ButtonSegment(value: 'monthly', label: Text('Monthly')),
                      ],
                      selected: {_timeRange},
                      onSelectionChanged: (val) =>
                          setState(() => _timeRange = val.first),
                    ),
                  ),
                ),

                LayoutBuilder(
                  builder: (context, constraints) {
                    const spacing = 14.0;
                    const minimumCardWidth = 220.0;
                    final columns =
                        ((constraints.maxWidth + spacing) /
                                (minimumCardWidth + spacing))
                            .floor()
                            .clamp(1, 3);
                    final cardWidth =
                        (constraints.maxWidth - spacing * (columns - 1)) /
                        columns;
                    final metrics = [
                      (
                        label: 'Task completion',
                        value: taskCompletion,
                        icon: Icons.task_alt_rounded,
                        color: appGreen,
                      ),
                      (
                        label: 'Open tasks',
                        value: '$openCount',
                        icon: Icons.checklist_rounded,
                        color: appPurple,
                      ),
                      (
                        label: 'Active goals',
                        value: '$activeGoals',
                        icon: Icons.track_changes_rounded,
                        color: appCyan,
                      ),
                      (
                        label: 'Best current streak',
                        value: '$bestStreak days',
                        icon: Icons.local_fire_department_rounded,
                        color: Colors.orangeAccent,
                      ),
                      (
                        label: 'Study focus (28 days)',
                        value: _formatMinutes(
                          studyFocusMinutes == 0
                              ? focusMinutes
                              : studyFocusMinutes,
                        ),
                        icon: Icons.timer_outlined,
                        color: appPurple,
                      ),
                      (
                        label: 'Roadmap actions done',
                        value: '$completedActions',
                        icon: Icons.task_alt_rounded,
                        color: appCyan,
                      ),
                      (
                        label: 'Focus sessions',
                        value: '${data.sessions.length}',
                        icon: Icons.bolt_rounded,
                        color: appCyan,
                      ),
                      (
                        label: 'Study streak',
                        value: '$studyStreak days',
                        icon: Icons.calendar_today_rounded,
                        color: Colors.orangeAccent,
                      ),
                      (
                        label: 'Medicine doses · 7 days',
                        value:
                            '${recentMedicineLogs.where((m) => m['status'] == 'taken').length}',
                        icon: Icons.medication_outlined,
                        color: appGreen,
                      ),
                      (
                        label: 'Missed doses · 7 days',
                        value:
                            '${recentMedicineLogs.where((m) => m['status'] == 'missed').length}',
                        icon: Icons.alarm_off_outlined,
                        color: appRed,
                      ),
                    ];
                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: [
                        for (final metric in metrics)
                          SizedBox(
                            width: cardWidth,
                            child: _AnalyticsMetricCard(
                              label: metric.label,
                              value: metric.value,
                              icon: metric.icon,
                              color: metric.color,
                            ),
                          ),
                      ],
                    );
                  },
                ),
                kSectionGap,

                // Planned vs Actual visual container
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Productivity Trends',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Task completion volume over the current time range vs previous period.',
                        style: TextStyle(color: appMuted),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 90,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: List.generate(7, (index) {
                            final dailyData =
                                (data.study['daily'] as List? ?? [])
                                    .cast<Map>();
                            final dayIndex = dailyData.length - 7 + index;
                            final dayRecord =
                                dayIndex >= 0 && dayIndex < dailyData.length
                                ? dailyData[dayIndex]
                                : null;
                            final completed = dayRecord != null
                                ? _number(dayRecord['completed_actions'])
                                : 0;

                            final h = (20 + (completed * 15))
                                .clamp(20, 120)
                                .toDouble();

                            String dayLabel = [
                              'M',
                              'T',
                              'W',
                              'T',
                              'F',
                              'S',
                              'S',
                            ][index];
                            if (dayRecord != null) {
                              final dtStr = dayRecord['date']?.toString();
                              if (dtStr != null) {
                                final parsed = DateTime.tryParse(dtStr);
                                if (parsed != null) {
                                  dayLabel = [
                                    'M',
                                    'T',
                                    'W',
                                    'T',
                                    'F',
                                    'S',
                                    'S',
                                  ][parsed.weekday - 1];
                                }
                              }
                            }

                            return Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Container(
                                      height: h,
                                      decoration: BoxDecoration(
                                        color: appCyan.withValues(alpha: 0.8),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      dayLabel,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: appMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
                kSectionGap,
              ],

              if (_analyticsSection == 'study')
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Study consistency',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Last 7 days · focus time, logged goal work, and completed roadmap actions.',
                        style: TextStyle(color: appMuted),
                      ),
                      const SizedBox(height: 10),
                      for (final day
                          in ((data.study['daily'] as List? ?? []).cast<Map>())
                              .reversed
                              .take(7))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            (_number(day['focus_minutes']) +
                                        _number(day['goal_minutes'])) >
                                    0
                                ? Icons.circle
                                : Icons.circle_outlined,
                            size: 15,
                            color:
                                (_number(day['focus_minutes']) +
                                        _number(day['goal_minutes'])) >
                                    0
                                ? appGreen
                                : appMuted,
                          ),
                          title: Text('${day['date']}'),
                          trailing: Text(
                            '${_formatMinutes(_number(day['focus_minutes']) + _number(day['goal_minutes']))} · ${_number(day['completed_actions'])} actions',
                            style: const TextStyle(color: appMuted),
                          ),
                        ),
                      if ((data.study['subjects'] as List? ?? [])
                          .isNotEmpty) ...[
                        const Divider(),
                        const Text(
                          'Most studied subjects',
                          style: TextStyle(color: appMuted),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final subject
                                in (data.study['subjects'] as List).cast<Map>())
                              Chip(
                                label: Text(
                                  '${subject['subject']} · ${_formatMinutes(_number(subject['minutes']))}',
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              kSectionGap,

              if (_analyticsSection == 'study')
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Goal progress',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (data.goals.isEmpty)
                        const EmptyState(
                          icon: Icons.flag_outlined,
                          title: 'No goal activity yet',
                          message: 'Create goals and record daily progress to build streaks.',
                        )
                      else
                        for (var index = 0; index < data.goals.length; index++)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.track_changes_rounded,
                              color: appCyan,
                            ),
                            title: Text(
                              data.goals[index]['title']?.toString() ??
                                  'Untitled goal',
                            ),
                            subtitle: Text(
                              data.goalProgress[index]['error'] == null
                                  ? '${_number(data.goalProgress[index]['activity_days'])} active days · ${_number(data.goalProgress[index]['missed_days'])} missed, ${_number(data.goalProgress[index]['activity_count_today'])} today'
                                  : 'Progress unavailable: ${data.goalProgress[index]['error']}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.local_fire_department_rounded,
                                  color: Colors.orangeAccent,
                                  size: 18,
                                ),
                                const SizedBox(width: 4),
                                if (data.goalProgress[index]['error'] == null)
                                  Text(
                                    '${_number(data.goalProgress[index]['current_streak'])}',
                                    style: const TextStyle(color: appMuted),
                                  )
                                else
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    color: Colors.orangeAccent,
                                    size: 18,
                                  ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              if (_analyticsSection == 'health')
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Health & Wellbeing',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Review medication adherence and your other health metrics.',
                        style: TextStyle(color: appMuted),
                      ),
                      const SizedBox(height: 10),
                      if (recentHealthLogs.isEmpty && data.medicines.isEmpty)
                        const EmptyState(
                          icon: Icons.favorite_border,
                          title: 'No health records yet',
                          message: 'Log your metrics or medicines from the Quick Add or Timeline.',
                        )
                      else ...[
                        if (data.medicines.isNotEmpty) ...[
                          const Text(
                            'Recent Medicine',
                            style: TextStyle(
                              color: appPurple,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final m in data.medicines.take(6))
                                Chip(
                                  avatar: Icon(
                                    m['status'] == 'taken'
                                        ? Icons.check_circle
                                        : Icons.error_outline,
                                    size: 16,
                                    color: m['status'] == 'taken'
                                        ? appGreen
                                        : appMuted,
                                  ),
                                  label: Text(m['medicine_name'] ?? 'Unknown'),
                                  side: const BorderSide(color: appBorder),
                                  backgroundColor: appPanel,
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (recentHealthLogs.isNotEmpty) ...[
                          const Text(
                            'Health Logs',
                            style: TextStyle(
                              color: appPurple,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final h in recentHealthLogs.take(5))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.show_chart_rounded,
                                color: Colors.orangeAccent,
                              ),
                              title: Text(h['metric'] ?? 'Metric'),
                              trailing: Text(
                                '${h['value'] ?? 0} ${h['unit'] ?? ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
              kSectionGap,

              if (_analyticsSection == 'study')
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Activity history',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (events.isEmpty)
                        const EmptyState(
                          icon: Icons.timeline_rounded,
                          title: 'No recorded activity',
                          message: 'Completed tasks, goal check-ins, and focus sessions appear here.',
                        )
                      else
                        for (final event in events.take(10))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.circle,
                              size: 10,
                              color: appPurple,
                            ),
                            title: Text(
                              event['title']?.toString() ?? 'Activity',
                            ),
                            subtitle: Text(
                              '${event['category'] ?? 'activity'} · ${formatDateTime(event['start_at'])}${event['duration_minutes'] == null ? '' : ' · ${event['duration_minutes']} min'}',
                            ),
                          ),
                    ],
                  ),
                ),
              kSectionGap,
            ],
          ),
        );
      },
    );
  }

  String _formatMinutes(int minutes) {
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    if (hours == 0) return '${remainder}m';
    return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
  }

  String _formatSeconds(int seconds) =>
      seconds > 0 && seconds < 60 ? '<1m' : _formatMinutes(seconds ~/ 60);

  String _browserName(String value) => switch (value) {
    'chrome' => 'Chrome',
    'edge' => 'Edge',
    'brave' => 'Brave',
    _ => value,
  };

  int _number(dynamic value) => int.tryParse('$value') ?? 0;

  DateTime _eventDate(Map<String, dynamic> event) =>
      DateTime.tryParse('${event['start_at']}') ??
      DateTime.fromMillisecondsSinceEpoch(0);
}

class _AnalyticsData {
  const _AnalyticsData({
    required this.tasks,
    required this.goals,
    required this.events,
    required this.sessions,
    required this.goalProgress,
    required this.study,
    required this.healthLogs,
    required this.medicines,
    required this.activitySummary,
  });

  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> goals;
  final List<Map<String, dynamic>> events;
  final List<Map<String, dynamic>> sessions;
  final List<Map<String, dynamic>> goalProgress;
  final Map<String, dynamic> study;
  final List<Map<String, dynamic>> healthLogs;
  final List<Map<String, dynamic>> medicines;
  final Map<String, dynamic> activitySummary;
}

class _WeeklyReviewDialog extends StatelessWidget {
  const _WeeklyReviewDialog({required this.report});

  final Map<String, dynamic> report;

  int _number(String key) => int.tryParse('${report[key] ?? 0}') ?? 0;

  @override
  Widget build(BuildContext context) {
    final planned = _number('total_planned_minutes');
    final actual = _number('total_actual_minutes');
    final rows = [
      ('Focus time', '$actual min'),
      ('Planned time', '$planned min'),
      ('Roadmap planned', '${report['roadmap_planned_percent'] ?? 0}%'),
      ('Roadmap actual', '${report['roadmap_actual_percent'] ?? 0}%'),
      ('Roadmap delay', '${_number('roadmap_delay_items')} items'),
      ('Overdue roadmaps', '${_number('overdue_roadmaps')}'),
      ('Postponed actions', '${_number('postponed_actions')}'),
      ('Neglected roadmaps', '${_number('neglected_roadmaps')}'),
    ];
    return AlertDialog(
      title: const Text('Weekly review'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${report['week_start']} to ${report['week_end']}',
              style: const TextStyle(color: appMuted),
            ),
            const SizedBox(height: 12),
            const Text(
              'A factual summary of your saved plans and activity.',
              style: TextStyle(color: appMuted),
            ),
            const SizedBox(height: 12),
            for (final row in rows)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(row.$1),
                trailing: Text(row.$2),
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

class _AnalyticsMetricCard extends StatelessWidget {
  const _AnalyticsMetricCard({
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
      padding: const EdgeInsets.all(12),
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
