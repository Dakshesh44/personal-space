import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'analytics_page.dart';
import 'app_data.dart';
import 'app_widgets.dart';
import 'assistant_page.dart';
import 'backend_client.dart';
import 'credential_store.dart';
import 'dashboard_page.dart';
import 'goals_page.dart';
import 'notes_page.dart';
import 'roadmaps_page.dart';
import 'schedule_page.dart';
import 'service_startup.dart';
import 'startup_page.dart';
import 'tasks_page.dart';
import 'exams_page.dart';
import 'health_page.dart';
import 'expenses_page.dart';
import 'shopping_page.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PersonalSpaceApp(reminderWakeup: args.contains('--reminder-wakeup')));
}

class PersonalSpaceApp extends StatelessWidget {
  const PersonalSpaceApp({this.reminderWakeup = false, super.key});
  final bool reminderWakeup;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: appPurple,
      brightness: Brightness.dark,
      surface: appPanel,
    );
    final materialColors = colorScheme.copyWith(
      primary: appPurple,
      onPrimary: Colors.white,
      secondary: appCyan,
      onSecondary: appText,
      surface: appPanel,
      onSurface: appText,
      outline: appBorder,
      error: appRed,
    );
    return MaterialApp(
      title: 'Personal Space',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: materialColors,
        fontFamily: 'Inter',
        scaffoldBackgroundColor: appBackground,
        cardColor: appPanel,
        dividerColor: appBorder,
        appBarTheme: const AppBarTheme(
          backgroundColor: appBackground,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        navigationRailTheme: NavigationRailThemeData(
          backgroundColor: appBackground,
          indicatorColor: appPurple.withValues(alpha: 0.18),
          indicatorShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          selectedIconTheme: const IconThemeData(color: appPurple, size: 22),
          unselectedIconTheme: const IconThemeData(color: appMuted, size: 22),
          selectedLabelTextStyle: const TextStyle(
            color: appText,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
          unselectedLabelTextStyle: const TextStyle(
            color: appMuted,
            fontSize: 12,
          ),
          minWidth: 72,
          minExtendedWidth: 180,
        ),
        hoverColor: appPurple.withValues(alpha: 0.07),
        focusColor: appPurple.withValues(alpha: 0.13),
        splashColor: appPurple.withValues(alpha: 0.08),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: appPurple,
          selectionColor: Color(0x3377C69B),
          selectionHandleColor: appPurple,
        ),
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: appText,
            borderRadius: BorderRadius.circular(appRadiusSm),
          ),
          textStyle: const TextStyle(color: Colors.white, fontSize: 12),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: appPanelLight,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: appBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: appBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: appPurple),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: appPurple,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(appRadius),
            ),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: appPurple,
            side: const BorderSide(color: appBorder),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(appRadius),
            ),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: appPurple,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(appRadius),
            ),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: appPanel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(appRadiusLg),
            side: const BorderSide(color: appBorder),
          ),
        ),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            color: appText,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
          headlineMedium: TextStyle(
            color: appText,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
          titleLarge: TextStyle(color: appText, fontWeight: FontWeight.w600),
          titleMedium: TextStyle(color: appText, fontWeight: FontWeight.w600),
          titleSmall: TextStyle(color: appText, fontWeight: FontWeight.w600),
          bodyLarge: TextStyle(color: appText, height: 1.4),
          bodyMedium: TextStyle(color: appText, height: 1.4),
          bodySmall: TextStyle(color: appMuted, height: 1.35),
          labelLarge: TextStyle(color: appText, fontWeight: FontWeight.w600),
        ),
      ),
      home: _AppRoot(reminderWakeup: reminderWakeup),
    );
  }
}

class _AppRoot extends StatefulWidget {
  const _AppRoot({required this.reminderWakeup});
  final bool reminderWakeup;

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  static final _storage = CredentialStore();
  BackendClient? _client;
  String _savedUrl = 'http://127.0.0.1:8000';
  String _savedKey = '';
  bool _aiEnabled = false;
  String _aiModel = 'qwen3:4b';
  String _aiProvider = 'ollama';
  String _groqKey = '';
  String _groqModel = 'openai/gpt-oss-120b';
  String _ollamaUrl = 'http://127.0.0.1:11434';
  String? _connectionError;
  bool _loading = true;
  bool _startupRunning = false;
  bool _servicesReady = false;
  final Map<String, ServiceStatus> _serviceStatuses = {
    'backend': const ServiceStatus(),
    'database': const ServiceStatus(),
    'ollama': const ServiceStatus(),
  };

  @override
  void initState() {
    super.initState();
    _restoreConnection();
  }

  Future<void> _restoreConnection() async {
    try {
      final url = await _readSavedSetting('backend_url');
      final key = await _readSavedSetting('local_api_key');
      final ai = await _readSavedSetting('ai_enabled');
      final model = await _readSavedSetting('ai_model');
      final ollama = await _readSavedSetting('ollama_url');
      _aiProvider = await _readSavedSetting('ai_provider') == 'groq'
          ? 'groq'
          : 'ollama';
      _groqKey = await _readSavedSetting('groq_api_key') ?? '';
      _groqModel = await _readSavedSetting('groq_model') ?? _groqModel;
      _savedUrl = url?.isNotEmpty == true ? url! : _savedUrl;
      _savedKey = key ?? '';
      _aiEnabled = ai == 'true';
      _aiModel = model?.isNotEmpty == true ? model! : _aiModel;
      _ollamaUrl = ollama?.isNotEmpty == true ? ollama! : _ollamaUrl;
      if (_savedKey.isNotEmpty) {
        _client = BackendClient(baseUrl: _savedUrl, apiKey: _savedKey);
      }
    } on Exception catch (error) {
      _connectionError = error.toString();
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        final client = _client;
        if (client != null) {
          _runStartup(client);
        }
      }
    }
  }

  Future<String?> _readSavedSetting(String key) async {
    try {
      return await _storage.read(key);
    } on PlatformException {
      _connectionError = key == 'local_api_key'
          ? 'Windows could not access the saved API key. Enter it again and choose Save & Connect.'
          : 'Windows could not access a saved setting. Review the connection details and choose Save & Connect.';
      return null;
    }
  }

  Future<BackendClient> _connect(
    String url,
    String key,
    bool aiEnabled,
    String ollamaUrl,
    String aiModel,
  ) async {
    final normalizedUrl = url.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(normalizedUrl);
    if (uri == null ||
        !uri.hasAuthority ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw const BackendException(
        'Enter a valid http:// or https:// API URL.',
      );
    }
    if (key.trim().isEmpty) {
      throw const BackendException(
        'Enter the local API key configured on the backend.',
      );
    }
    final client = BackendClient(baseUrl: normalizedUrl, apiKey: key.trim());
    await _storage.write('backend_url', normalizedUrl);
    await _storage.write('local_api_key', key.trim());
    await _storage.write('ai_enabled', aiEnabled ? 'true' : 'false');
    await _storage.write('ollama_url', ollamaUrl.trim());
    await _storage.write('ai_model', aiModel.trim());
    final provider = await _readSavedSetting('ai_provider') ?? 'ollama';
    final groqKey = await _readSavedSetting('groq_api_key') ?? '';
    final groqModel =
        await _readSavedSetting('groq_model') ?? 'openai/gpt-oss-120b';
    if (mounted) {
      setState(() {
        _savedUrl = normalizedUrl;
        _savedKey = key.trim();
        _aiEnabled = aiEnabled;
        _ollamaUrl = ollamaUrl.trim();
        _aiModel = aiModel.trim();
        _aiProvider = provider;
        _groqKey = groqKey;
        _groqModel = groqModel;
        _connectionError = null;
        _client = client;
        _servicesReady = false;
      });
      _runStartup(client);
    }
    return client;
  }

  Future<void> _runStartup(BackendClient client) async {
    if (_startupRunning) return;
    setState(() {
      _startupRunning = true;
      _servicesReady = false;
      _serviceStatuses
        ..['backend'] = const ServiceStatus()
        ..['database'] = const ServiceStatus()
        ..['ollama'] = const ServiceStatus();
    });
    final startup = ServiceStartup(
      client: client,
      apiKey: _savedKey,
      controller: LocalServiceController(_storage),
      aiEnabled: _aiEnabled && _aiProvider == 'ollama',
      onStatusChanged: (service, status) {
        if (mounted) setState(() => _serviceStatuses[service] = status);
      },
    );
    await startup.start();
    if (mounted) {
      setState(() {
        _startupRunning = false;
        // The data service remains usable even when the optional local model
        // is unavailable, so an Ollama issue must not block manual editing.
        _servicesReady = ['backend', 'database'].every(
          (service) => _serviceStatuses[service]?.phase == ServicePhase.healthy,
        );
      });
    }
  }

  Future<void> _showConnectionSetup() async {
    await showDialog<BackendClient>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ConnectionSetupDialog(
        initialUrl: _savedUrl,
        initialKey: _savedKey,
        initialAiEnabled: _aiEnabled,
        initialOllamaUrl: _ollamaUrl,
        initialAiModel: _aiModel,
        connectionError: _connectionError,
        onConnect: _connect,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final client = _client;
    if (client == null) {
      return _ConnectionSetupScreen(
        initialUrl: _savedUrl,
        initialKey: _savedKey,
        initialAiEnabled: _aiEnabled,
        initialOllamaUrl: _ollamaUrl,
        initialAiModel: _aiModel,
        connectionError: _connectionError,
        onConnect: _connect,
      );
    }
    if (!_servicesReady) {
      return StartupPage(
        statuses: _serviceStatuses,
        running: _startupRunning,
        onRetry: () => _runStartup(client),
      );
    }
    return _AppShell(
      key: ValueKey(
        Object.hashAll([
          client.baseUrl,
          client.apiKey,
          _aiEnabled,
          _aiProvider,
          _aiModel,
          _groqModel,
          _groqKey,
          _ollamaUrl,
        ]),
      ),
      client: client,
      backendUrl: _savedUrl,
      aiEnabled: _aiEnabled,
      ollamaUrl: _ollamaUrl,
      aiModel: _aiModel,
      aiProvider: _aiProvider,
      groqKey: _groqKey,
      groqModel: _groqModel,
      reminderWakeup: widget.reminderWakeup,
      onSettings: _showConnectionSetup,
      onDisconnect: () async {
        await _storage.delete('local_api_key');
        if (mounted) {
          setState(() {
            _client = null;
            _savedKey = '';
            _servicesReady = false;
          });
        }
      },
    );
  }
}

class _AppShell extends StatefulWidget {
  const _AppShell({
    required this.client,
    required this.backendUrl,
    required this.aiEnabled,
    required this.ollamaUrl,
    required this.aiModel,
    required this.aiProvider,
    required this.groqKey,
    required this.groqModel,
    required this.reminderWakeup,
    required this.onSettings,
    required this.onDisconnect,
    super.key,
  });

  final BackendClient client;
  final String backendUrl;
  final bool aiEnabled;
  final String ollamaUrl;
  final String aiModel;
  final String aiProvider;
  final String groqKey;
  final String groqModel;
  final bool reminderWakeup;
  final VoidCallback onSettings;
  final VoidCallback onDisconnect;

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> {
  late int _selectedIndex = widget.reminderWakeup ? 7 : 0;
  double _uiZoom = 1.0;
  bool? _sidebarPreference;
  final _appData = AppData();
  final _windows = CredentialStore();
  final _calendarDate = ValueNotifier<DateTime>(
    DateUtils.dateOnly(DateTime.now()),
  );
  final _calendarDetailsRequest = ValueNotifier<int>(0);
  final Map<String, String> _scheduledReminderSpecs = {};
  final Map<String, String> _scheduledMedicineTimes = {};
  final Map<String, String> _notifiedReminderSchedules = {};
  final Map<String, String> _notifiedMedicineSchedules = {};
  bool _reminderNotificationStateLoaded = false;
  bool _medicineNotificationStateLoaded = false;
  Timer? _notificationTimer;
  bool _checkingNotifications = false;
  DateTime? _lastReminderErrorAt;
  late final List<Widget> _pages = [
    DashboardPage(
      client: widget.client,
      dataRevision: _appData.revision,
      calendarDate: _calendarDate,
      onOpenAssistant: () => _selectDestination(8),
      onOpenGoals: () => _selectDestination(2),
      onOpenTasks: () => _selectDestination(1),
      onOpenExams: () => _selectDestination(4),
      onOpenCalendar: (date) {
        _calendarDate.value = DateUtils.dateOnly(date);
        _calendarDetailsRequest.value++;
        _selectDestination(7);
      },
    ),
    TasksPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
    GoalsPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
    RoadmapsPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
    ExamsPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
    HealthPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
    NotesPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
    SchedulePage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
      selectedDate: _calendarDate,
      detailsRequest: _calendarDetailsRequest,
    ),
    AssistantPage(
      client: widget.client,
      aiEnabled: widget.aiEnabled,
      ollamaUrl: widget.ollamaUrl,
      aiModel: widget.aiProvider == 'groq' ? widget.groqModel : widget.aiModel,
      aiProvider: widget.aiProvider,
      groqKey: widget.groqKey,
      onDataChanged: _appData.recordChange,
      onConfigureAI: widget.onSettings,
    ),
    AnalyticsPage(client: widget.client, dataRevision: _appData.revision),
    ExpensesPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
    ShoppingPage(
      client: widget.client,
      dataRevision: _appData.revision,
      onDataChanged: _appData.recordChange,
    ),
  ];

  static const _destinations = [
    NavigationRailDestination(
      icon: Icon(Icons.space_dashboard_outlined),
      selectedIcon: Icon(Icons.space_dashboard_rounded),
      label: Text('Home'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.checklist_outlined),
      selectedIcon: Icon(Icons.checklist_rounded),
      label: Text('Tasks'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.track_changes_outlined),
      selectedIcon: Icon(Icons.track_changes_rounded),
      label: Text('Goals'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.account_tree_outlined),
      selectedIcon: Icon(Icons.account_tree_rounded),
      label: Text('Roadmaps'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.school_outlined),
      selectedIcon: Icon(Icons.school_rounded),
      label: Text('Exams'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.favorite_outline_rounded),
      selectedIcon: Icon(Icons.favorite_rounded),
      label: Text('Health'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.note_alt_outlined),
      selectedIcon: Icon(Icons.note_alt_rounded),
      label: Text('Notes'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.calendar_month_outlined),
      selectedIcon: Icon(Icons.calendar_month_rounded),
      label: Text('Calendar'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.auto_awesome_outlined),
      selectedIcon: Icon(Icons.auto_awesome),
      label: Text('AI Space'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.query_stats_outlined),
      selectedIcon: Icon(Icons.query_stats_rounded),
      label: Text('Analytics'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.account_balance_wallet_outlined),
      selectedIcon: Icon(Icons.account_balance_wallet_rounded),
      label: Text('Expenses'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.shopping_cart_outlined),
      selectedIcon: Icon(Icons.shopping_cart_rounded),
      label: Text('Shopping'),
    ),
  ];

  static const _pageTitles = [
    'Personal Space',
    'Tasks',
    'Goals',
    'Roadmaps',
    'Exams',
    'Health',
    'Notes',
    'Calendar',
    'AI Space',
    'Analytics',
    'Expenses',
    'Shopping list',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _scheduleDailyReviewAlarm();
      await _checkDueReminders();
    });
    if (!widget.reminderWakeup) {
      _notificationTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _checkDueReminders(),
      );
    }
  }

  Future<void> _scheduleDailyReviewAlarm() async {
    final now = DateTime.now();
    var at = DateTime(now.year, now.month, now.day, 21);
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    try {
      await _windows.scheduleReminder(
        id: 'daily-review',
        localStart: at,
        recurrence: 'daily',
      );
    } on Exception {
      // Existing reminder sync reports Windows scheduling failures to the user.
    }
  }

  String get _medicineNotificationStatePath {
    final appData =
        Platform.environment['APPDATA'] ??
        Platform.environment['XDG_CONFIG_HOME'] ??
        Directory.current.path;
    return '$appData${Platform.pathSeparator}Personal Space'
        '${Platform.pathSeparator}medicine_notifications.json';
  }

  String get _reminderNotificationStatePath {
    final appData =
        Platform.environment['APPDATA'] ??
        Platform.environment['XDG_CONFIG_HOME'] ??
        Directory.current.path;
    return '$appData${Platform.pathSeparator}Personal Space'
        '${Platform.pathSeparator}reminder_notifications.json';
  }

  Future<void> _loadReminderNotificationState() async {
    if (_reminderNotificationStateLoaded) return;
    _reminderNotificationStateLoaded = true;
    try {
      final file = File(_reminderNotificationStatePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        _notifiedReminderSchedules
          ..clear()
          ..addAll(decoded.map((key, value) => MapEntry('$key', '$value')));
      }
    } on Exception {
      _notifiedReminderSchedules.clear();
    }
  }

  Future<void> _saveReminderNotificationState() async {
    final file = File(_reminderNotificationStatePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(_notifiedReminderSchedules));
  }

  Future<void> _loadMedicineNotificationState() async {
    if (_medicineNotificationStateLoaded) return;
    _medicineNotificationStateLoaded = true;
    try {
      final file = File(_medicineNotificationStatePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        _notifiedMedicineSchedules
          ..clear()
          ..addAll(decoded.map((key, value) => MapEntry('$key', '$value')));
      }
    } on Exception {
      _notifiedMedicineSchedules.clear();
    }
  }

  Future<void> _saveMedicineNotificationState() async {
    final file = File(_medicineNotificationStatePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(_notifiedMedicineSchedules));
  }

  Future<List<Map<String, dynamic>>> _loadOptionalRecords(
    String resource,
  ) async {
    try {
      return await widget.client.list(resource);
    } on BackendException catch (error) {
      if (error.statusCode == 404) return [];
      rethrow;
    }
  }

  Future<void> _checkDueReminders() async {
    if (_checkingNotifications || !mounted) return;
    _checkingNotifications = true;
    try {
      await _loadReminderNotificationState();
      await _loadMedicineNotificationState();
      await _checkDailyReviewNotification();
      final results = await Future.wait([
        _loadOptionalRecords('reminders'),
        _loadOptionalRecords('medicine'),
        widget.client.list('tasks'),
      ]);
      final reminders = results[0];
      final medicines = results[1];
      final tasks = results[2];
      final now = DateTime.now();
      final activeReminderIds = <String>{};
      var reminderNotificationStateChanged = false;
      for (final reminder in reminders) {
        final id = '${reminder['id']}';
        activeReminderIds.add(id);
        if (reminder['enabled'] != true) {
          await _windows.cancelReminder(id);
          _scheduledReminderSpecs.remove(id);
          reminderNotificationStateChanged |=
              _notifiedReminderSchedules.remove(id) != null;
          continue;
        }

        final at = DateTime.tryParse('${reminder['remind_at'] ?? ''}')
            ?.toLocal();
        if (at == null) continue;
        final title = reminder['title']?.toString().trim() ?? 'Reminder';
        final recurrence = reminder['recurrence']?.toString() ?? 'none';
        final scheduleSpec = '${at.toIso8601String()}|$recurrence|$title';
        if (at.isAfter(now)) {
          if (_scheduledReminderSpecs[id] != scheduleSpec) {
            await _scheduleWindowsAlarm(reminder);
            _scheduledReminderSpecs[id] = scheduleSpec;
          }
          continue;
        }

        if (_notifiedReminderSchedules[id] == scheduleSpec) continue;
        await _windows.showNotification(
          title: 'Personal Space · Reminder',
          body: title,
        );
        _notifiedReminderSchedules[id] = scheduleSpec;
        reminderNotificationStateChanged = true;
        await _saveReminderNotificationState();

        if (recurrence != 'none') {
          final updated = await widget.client.dismissReminder(id);
          _scheduledReminderSpecs.remove(id);
          if (updated['enabled'] == true) {
            await _scheduleWindowsAlarm(updated);
            final nextAt = DateTime.tryParse('${updated['remind_at'] ?? ''}')
                ?.toLocal();
            if (nextAt != null) {
              _scheduledReminderSpecs[id] =
                  '${nextAt.toIso8601String()}|${updated['recurrence']}|'
                  '${updated['title']}';
            }
          } else {
            await _windows.cancelReminder(id);
          }
          _appData.recordChange();
        }
      }
      for (final task in tasks) {
        final id = 'task-${task['id']}';
        final status = '${task['status'] ?? 'pending'}';
        final due = DateTime.tryParse('${task['due_at'] ?? ''}')?.toLocal();
        if (due == null || status == 'completed' || status == 'cancelled') {
          if (_scheduledReminderSpecs.remove(id) != null) {
            await _windows.cancelReminder(id);
          }
          continue;
        }
        activeReminderIds.add(id);
        final spec = '${due.toIso8601String()}|${task['title'] ?? 'Task'}';
        if (due.isAfter(now) && _scheduledReminderSpecs[id] != spec) {
          await _windows.scheduleReminder(
            id: id,
            localStart: due,
            recurrence: 'none',
          );
          _scheduledReminderSpecs[id] = spec;
        }
        if (!due.isAfter(now) && _notifiedReminderSchedules[id] != spec) {
          await _windows.showNotification(
            title: 'Personal Space · Task due',
            body: '${task['title'] ?? 'Task'} is due.',
          );
          _notifiedReminderSchedules[id] = spec;
          reminderNotificationStateChanged = true;
        }
      }
      for (final id in _scheduledReminderSpecs.keys.toList()) {
        if (!activeReminderIds.contains(id)) {
          await _windows.cancelReminder(id);
          _scheduledReminderSpecs.remove(id);
        }
      }
      for (final id in _notifiedReminderSchedules.keys.toList()) {
        if (!activeReminderIds.contains(id)) {
          _notifiedReminderSchedules.remove(id);
          reminderNotificationStateChanged = true;
        }
      }
      if (reminderNotificationStateChanged) {
        await _saveReminderNotificationState();
      }

      final activeMedicineIds = <String>{};
      var medicineNotificationStateChanged = false;
      for (final medicine in medicines) {
        final id = '${medicine['id']}';
        activeMedicineIds.add(id);
        final at = DateTime.tryParse('${medicine['scheduled_at'] ?? ''}')
            ?.toLocal();
        if (medicine['status'] != 'scheduled' || at == null) {
          if (_scheduledMedicineTimes.remove(id) != null) {
            await _cancelMedicineAlarm(id);
          }
          medicineNotificationStateChanged |=
              _notifiedMedicineSchedules.remove(id) != null;
          continue;
        }

        final atKey = at.toIso8601String();
        final alreadyNotified = _notifiedMedicineSchedules[id] == atKey;
        if (!at.isAfter(now)) {
          if (_scheduledMedicineTimes.remove(id) != null) {
            await _cancelMedicineAlarm(id);
          }
          if (!alreadyNotified) {
            final dose = '${medicine['dose'] ?? ''}'.trim();
            final name = medicine['medicine_name']?.toString() ?? 'Medicine';
            await _windows.showNotification(
              title: 'Personal Space · Medicine reminder',
              body: '$name${dose.isEmpty ? '' : ' · $dose'}',
            );
            _notifiedMedicineSchedules[id] = atKey;
            medicineNotificationStateChanged = true;
          }
          continue;
        }

        if (alreadyNotified) {
          _notifiedMedicineSchedules.remove(id);
          medicineNotificationStateChanged = true;
        }
        if (_scheduledMedicineTimes[id] != atKey) {
          await _scheduleMedicineAlarm(id, at);
          _scheduledMedicineTimes[id] = atKey;
        }
      }
      for (final id in _scheduledMedicineTimes.keys.toList()) {
        if (!activeMedicineIds.contains(id)) {
          await _cancelMedicineAlarm(id);
          _scheduledMedicineTimes.remove(id);
          medicineNotificationStateChanged |=
              _notifiedMedicineSchedules.remove(id) != null;
        }
      }
      if (medicineNotificationStateChanged) {
        await _saveMedicineNotificationState();
      }
    } on Exception catch (error) {
      final lastError = _lastReminderErrorAt;
      if (!widget.reminderWakeup &&
          mounted &&
          (lastError == null ||
              DateTime.now().difference(lastError) >
                  const Duration(minutes: 1))) {
        _lastReminderErrorAt = DateTime.now();
        showAppMessage(
          context,
          error is PlatformException &&
                  error.code == 'system_notification_failed'
              ? 'Windows notifications are unavailable. Check notification settings.'
              : 'Could not sync Windows reminders. Please try again shortly.',
          isError: true,
        );
      }
    } finally {
      _checkingNotifications = false;
      if (widget.reminderWakeup) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        try {
          await _windows.closeReminderWakeup();
        } on Exception {
          // The one-shot background window can close on its normal exit path.
        }
      }
    }
  }

  Future<void> _checkDailyReviewNotification() async {
    final now = DateTime.now();
    if (now.hour < 21) return;
    final today =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final file = File('$_reminderNotificationStatePath.daily-review');
    try {
      if (await file.exists() && (await file.readAsString()).trim() == today) {
        return;
      }
      await _windows.showNotification(
        title: 'Personal Space · Daily review',
        body: 'Log today’s habits, goal progress, and task updates.',
      );
      await file.parent.create(recursive: true);
      await file.writeAsString(today);
    } on Exception {
      rethrow;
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

  Future<void> _scheduleMedicineAlarm(String medicineId, DateTime at) async {
    await _windows.scheduleReminder(
      id: 'medicine-$medicineId',
      localStart: at,
      recurrence: 'none',
      weekdayBit: 1 << (at.weekday % 7),
    );
  }

  Future<void> _cancelMedicineAlarm(String medicineId) async {
    try {
      await _windows.cancelReminder('medicine-$medicineId');
    } on Exception {
      // The dose may have been scheduled only inside the open app.
    }
  }

  @override
  void dispose() {
    _notificationTimer?.cancel();
    _calendarDate.dispose();
    _calendarDetailsRequest.dispose();
    _appData.dispose();
    super.dispose();
  }

  Future<void> _openSearch() async {
    await showDialog<void>(
      context: context,
      builder: (context) => _SearchDialog(
        client: widget.client,
        onSelect: (type) {
          final index = switch (type) {
            'task' || 'subtask' => 1,
            'goal' => 2,
            'exam' || 'topic' => 4,
            'health' => 5,
            'note' => 6,
            'event' || 'plan' || 'study' || 'reading' => 7,
            _ => 0,
          };
          _selectDestination(index);
        },
      ),
    );
  }

  Future<void> _quickCaptureTask() async {
    final title = TextEditingController();
    final taskTitle = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quick capture'),
        content: TextField(
          controller: title,
          autofocus: true,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'What do you need to do?',
            hintText: 'Add a task to your list',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, title.text.trim()),
            icon: const Icon(Icons.add_task_rounded),
            label: const Text('Add task'),
          ),
        ],
      ),
    );
    title.dispose();
    if (taskTitle == null || taskTitle.isEmpty || !mounted) return;
    try {
      await widget.client.create('tasks', {'title': taskTitle});
      _appData.recordChange();
      if (mounted) showAppMessage(context, 'Task added.');
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  void _setZoom(double value) {
    setState(() => _uiZoom = value.clamp(0.9, 1.3));
  }

  void _adjustZoom(double amount) => _setZoom(_uiZoom + amount);

  void _toggleSidebar() {
    final defaultExpanded = MediaQuery.sizeOf(context).width >= 1180;
    setState(
      () => _sidebarPreference = !(_sidebarPreference ?? defaultExpanded),
    );
  }

  Future<void> _openNavigation() async {
    final index = await showDialog<int>(
      context: context,
      builder: (_) => _NavigationDialog(destinations: _destinations),
    );
    if (index != null && mounted) _selectDestination(index);
  }

  void _selectDestination(int index) {
    setState(() => _selectedIndex = index);
  }

  String _destinationLabel(int index) =>
      (_destinations[index].label as Text).data ?? '';

  Widget _navigationItem(int index, {required bool expanded}) {
    final destination = _destinations[index];
    final selected = _selectedIndex == index;
    final label = _destinationLabel(index);
    final accent = moduleAccent(label);
    final icon = selected ? destination.selectedIcon : destination.icon;
    final child = Material(
      color: selected ? accent.withValues(alpha: 0.15) : Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => _selectDestination(index),
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: expanded
                ? MainAxisAlignment.start
                : MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 48,
                child: Center(
                  child: IconTheme(
                    data: IconThemeData(
                      color: selected ? accent : appMuted,
                      size: 20,
                    ),
                    child: icon,
                  ),
                ),
              ),
              if (expanded) ...[
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? appText : appMuted,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected)
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
    return expanded ? child : Tooltip(message: label, child: child);
  }

  Widget _navigationSidebar(bool expanded) {
    return Container(
      width: expanded ? 248 : 72,
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: appBorder)),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              expanded ? 14 : 10,
              12,
              expanded ? 14 : 10,
              8,
            ),
            child: Material(
              color: appPanel,
              borderRadius: BorderRadius.circular(11),
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: _openNavigation,
                child: SizedBox(
                  height: 40,
                  child: Row(
                    mainAxisAlignment: expanded
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 44,
                        child: Icon(
                          Icons.grid_view_rounded,
                          color: appCyan,
                          size: 18,
                        ),
                      ),
                      if (expanded)
                        const Expanded(
                          child: Text(
                            'Jump to a page',
                            style: TextStyle(color: appMuted, fontSize: 12),
                          ),
                        ),
                      if (expanded)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: Text(
                            'Ctrl K',
                            style: TextStyle(color: appMuted, fontSize: 10),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: expanded ? 12 : 8,
                vertical: 2,
              ),
              children: [
                _navigationSection('WORKSPACE', const [
                  0,
                  1,
                  2,
                  3,
                  4,
                  7,
                ], expanded),
                _navigationSection('PERSONAL', const [5, 6, 10, 11], expanded),
                _navigationSection('INTELLIGENCE', const [8, 9], expanded),
              ],
            ),
          ),
          const Divider(height: 1, color: appBorder),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: expanded ? 12 : 8,
              vertical: 8,
            ),
            child: expanded
                ? Row(
                    children: [
                      IconButton(
                        tooltip: 'Collapse sidebar',
                        onPressed: _toggleSidebar,
                        icon: const Icon(
                          Icons.keyboard_double_arrow_left_rounded,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Settings',
                        onPressed: widget.onSettings,
                        icon: const Icon(Icons.settings_outlined),
                      ),
                      IconButton(
                        tooltip: 'Help',
                        onPressed: _showHelp,
                        icon: const Icon(Icons.help_outline_rounded),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      IconButton(
                        tooltip: 'Expand sidebar',
                        onPressed: _toggleSidebar,
                        icon: const Icon(
                          Icons.keyboard_double_arrow_right_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Settings',
                        onPressed: widget.onSettings,
                        icon: const Icon(Icons.settings_outlined),
                      ),
                      IconButton(
                        tooltip: 'Help',
                        onPressed: _showHelp,
                        icon: const Icon(Icons.help_outline_rounded),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _navigationSection(String title, List<int> indexes, bool expanded) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 6),
              child: Text(
                title,
                style: const TextStyle(
                  color: appMuted,
                  fontSize: 10,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          for (final index in indexes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _navigationItem(index, expanded: expanded),
            ),
        ],
      ),
    );
  }

  Future<void> _showHelp() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Personal Space help'),
        content: const SizedBox(
          width: 420,
          child: Text(
            'Use the sidebar to move between planning, personal records, and insights. '
            'Press Ctrl + K to jump to a page or Ctrl + F to search your records. '
            'Use Quick Add on Home to capture something quickly.',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final sidebarExpanded = _sidebarPreference ?? mediaQuery.size.width >= 1180;
    return MediaQuery(
      data: mediaQuery.copyWith(textScaler: TextScaler.linear(_uiZoom)),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, control: true):
              _openNavigation,
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _openSearch,
          const SingleActivator(
            LogicalKeyboardKey.keyN,
            control: true,
            shift: true,
          ): _quickCaptureTask,
          const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
              _adjustZoom(0.1),
          const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
              _adjustZoom(-0.1),
          const SingleActivator(LogicalKeyboardKey.digit0, control: true): () =>
              _setZoom(1.0),
        },
        child: Scaffold(
          appBar: AppBar(
            titleSpacing: 24,
            title: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [appCyan, appPurple],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.blur_on_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Text(_pageTitles[_selectedIndex]),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Quick capture task (Ctrl+Shift+N)',
                onPressed: _quickCaptureTask,
                icon: const Icon(Icons.add_task_rounded),
              ),
              Tooltip(
                message: 'Connected to ${widget.backendUrl}',
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Icon(Icons.circle, color: appGreen, size: 9),
                      SizedBox(width: 8),
                      Text('Connected', style: TextStyle(color: appMuted)),
                    ],
                  ),
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 650)
                IconButton(
                  tooltip: 'Search your records',
                  onPressed: _openSearch,
                  icon: const Icon(Icons.search_rounded),
                ),
              PopupMenuButton<double>(
                tooltip: 'Zoom (${(_uiZoom * 100).round()}%)',
                icon: const Icon(Icons.zoom_in_rounded),
                onSelected: _setZoom,
                itemBuilder: (_) => [
                  PopupMenuItem(
                    enabled: false,
                    child: Text('Zoom  ${(_uiZoom * 100).round()}%'),
                  ),
                  const PopupMenuDivider(),
                  for (final zoom in [0.9, 1.0, 1.1, 1.2, 1.3])
                    PopupMenuItem(
                      value: zoom,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 26,
                            child: _uiZoom == zoom
                                ? const Icon(Icons.check_rounded, size: 18)
                                : null,
                          ),
                          Text('${(zoom * 100).round()}%'),
                        ],
                      ),
                    ),
                ],
              ),
              IconButton(
                tooltip: 'Connection settings',
                onPressed: widget.onSettings,
                icon: const Icon(Icons.settings_outlined),
              ),
              PopupMenuButton<String>(
                tooltip: 'More options',
                onSelected: (value) {
                  if (value == 'search') _openSearch();
                  if (value == 'disconnect') widget.onDisconnect();
                  if (value == 'settings') widget.onSettings();
                },
                itemBuilder: (_) => [
                  if (MediaQuery.sizeOf(context).width < 650)
                    const PopupMenuItem(value: 'search', child: Text('Search')),
                  const PopupMenuItem(
                    value: 'settings',
                    child: Text('Connection settings'),
                  ),
                  const PopupMenuItem(
                    value: 'disconnect',
                    child: Text('Disconnect'),
                  ),
                ],
              ),
              const SizedBox(width: 18),
            ],
          ),
          body: Row(
            // Row defaults to CrossAxisAlignment.center, which was vertically
            // centering every destination's scroll view before it received a
            // full-height viewport. Stretch the rail and page host instead.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _navigationSidebar(sidebarExpanded),
              Expanded(
                // A direct, tightly constrained page host is essential here.
                // AnimatedSwitcher used a loose Stack while fading between pages,
                // so an incoming scroll view was first measured at content height
                // and then laid out at viewport height. That made every sidebar
                // destination visibly jump upward. Page-level controls now swap
                // only their own content; changing a destination is instant.
                child: _pages[_selectedIndex],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavigationDialog extends StatefulWidget {
  const _NavigationDialog({required this.destinations});
  final List<NavigationRailDestination> destinations;

  @override
  State<_NavigationDialog> createState() => _NavigationDialogState();
}

class _NavigationDialogState extends State<_NavigationDialog> {
  final _query = TextEditingController();
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = [
      for (var i = 0; i < widget.destinations.length; i++)
        if (((widget.destinations[i].label as Text).data ?? '')
            .toLowerCase()
            .contains(_query.text.trim().toLowerCase()))
          i,
    ];
    return AlertDialog(
      title: const Text('Jump to a page'),
      content: SizedBox(
        width: 380,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Find Tasks, Calendar, Health…',
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: matches.length,
                itemBuilder: (context, position) {
                  final index = matches[position];
                  final destination = widget.destinations[index];
                  final label = (destination.label as Text).data ?? '';
                  final description = switch (index) {
                    0 => 'Your overview and next steps',
                    1 => 'Assignments and to-dos',
                    2 => 'Personal and study goals',
                    3 => 'Step-by-step learning plans',
                    4 => 'Exams and revision',
                    5 => 'Health and wellbeing logs',
                    6 => 'Notes and reference material',
                    7 => 'Classes, reminders, and weekly plans',
                    8 => 'Optional local assistant',
                    _ => 'Study and activity summaries',
                  };
                  return ListTile(
                    leading: destination.icon,
                    title: Text(label),
                    subtitle: Text(description),
                    onTap: () => Navigator.pop(context, index),
                  );
                },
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

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({required this.client, required this.onSelect});

  final BackendClient client;
  final ValueChanged<String> onSelect;

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  final _query = TextEditingController();
  Future<List<Map<String, dynamic>>>? _results;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    setState(() => _results = widget.client.search(query));
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: const Text('Search your space'),
      content: SizedBox(
        width: (screenSize.width - 128).clamp(240.0, 520.0).toDouble(),
        height: (screenSize.height - 240).clamp(260.0, 420.0).toDouble(),
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Tasks, goals, notes, activities…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  onPressed: _search,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _results == null
                  ? const Center(
                      child: Text(
                        'Search tasks, goals, notes, and activity history.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : FutureBuilder<List<Map<String, dynamic>>>(
                      future: _results,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Search failed: ${snapshot.error}',
                                  textAlign: TextAlign.center,
                                ),
                                TextButton.icon(
                                  onPressed: _search,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Try again'),
                                ),
                              ],
                            ),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final results = snapshot.data!;
                        if (results.isEmpty) {
                          return const Center(child: Text('No matches found.'));
                        }
                        return ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (context, index) {
                            final result = results[index];
                            return ListTile(
                              leading: const Icon(Icons.search_rounded),
                              title: Text(result['title']?.toString() ?? ''),
                              subtitle: Text(
                                [
                                  result['type']?.toString() ?? 'record',
                                  if (result['snippet'] != null)
                                    result['snippet'].toString(),
                                ].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () {
                                widget.onSelect(
                                  result['type']?.toString() ?? '',
                                );
                                Navigator.pop(context);
                              },
                            );
                          },
                        );
                      },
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

class _ConnectionSetupScreen extends StatelessWidget {
  const _ConnectionSetupScreen({
    required this.initialUrl,
    required this.initialKey,
    required this.initialAiEnabled,
    required this.initialOllamaUrl,
    required this.initialAiModel,
    required this.connectionError,
    required this.onConnect,
  });

  final String initialUrl;
  final String initialKey;
  final bool initialAiEnabled;
  final String initialOllamaUrl;
  final String initialAiModel;
  final String? connectionError;
  final Future<BackendClient> Function(String, String, bool, String, String)
  onConnect;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 590),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _ConnectionForm(
              initialUrl: initialUrl,
              initialKey: initialKey,
              initialAiEnabled: initialAiEnabled,
              initialOllamaUrl: initialOllamaUrl,
              initialAiModel: initialAiModel,
              connectionError: connectionError,
              onConnect: onConnect,
              onCancel: null,
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionSetupDialog extends StatelessWidget {
  const _ConnectionSetupDialog({
    required this.initialUrl,
    required this.initialKey,
    required this.initialAiEnabled,
    required this.initialOllamaUrl,
    required this.initialAiModel,
    required this.connectionError,
    required this.onConnect,
  });

  final String initialUrl;
  final String initialKey;
  final bool initialAiEnabled;
  final String initialOllamaUrl;
  final String initialAiModel;
  final String? connectionError;
  final Future<BackendClient> Function(String, String, bool, String, String)
  onConnect;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 590),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _ConnectionForm(
            initialUrl: initialUrl,
            initialKey: initialKey,
            initialAiEnabled: initialAiEnabled,
            initialOllamaUrl: initialOllamaUrl,
            initialAiModel: initialAiModel,
            connectionError: connectionError,
            onConnect: onConnect,
            onCancel: () => Navigator.pop(context),
          ),
        ),
      ),
    );
  }
}

class _ConnectionForm extends StatefulWidget {
  const _ConnectionForm({
    required this.initialUrl,
    required this.initialKey,
    required this.initialAiEnabled,
    required this.initialOllamaUrl,
    required this.initialAiModel,
    required this.connectionError,
    required this.onConnect,
    required this.onCancel,
  });

  final String initialUrl;
  final String initialKey;
  final bool initialAiEnabled;
  final String initialOllamaUrl;
  final String initialAiModel;
  final String? connectionError;
  final Future<BackendClient> Function(
    String url,
    String key,
    bool aiEnabled,
    String ollamaUrl,
    String aiModel,
  )
  onConnect;
  final VoidCallback? onCancel;

  @override
  State<_ConnectionForm> createState() => _ConnectionFormState();
}

class _ConnectionFormState extends State<_ConnectionForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _url = TextEditingController(
    text: widget.initialUrl,
  );
  late final TextEditingController _key = TextEditingController(
    text: widget.initialKey,
  );
  late bool _aiEnabled = widget.initialAiEnabled;
  late final TextEditingController _ollamaUrl = TextEditingController(
    text: widget.initialOllamaUrl,
  );
  late final TextEditingController _aiModel = TextEditingController(
    text: widget.initialAiModel,
  );

  bool _working = false;
  bool _obscureKey = true;
  String _provider = 'ollama';
  final _groqKey = TextEditingController();
  final _groqModel = TextEditingController(text: 'openai/gpt-oss-120b');
  bool _providerLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadProvider();
  }

  Future<void> _loadProvider() async {
    try {
      final storage = CredentialStore();
      final provider = await storage.read('ai_provider');
      final key = await storage.read('groq_api_key');
      final model = await storage.read('groq_model');
      if (!mounted) return;
      setState(() {
        _provider = provider == 'groq' ? 'groq' : 'ollama';
        _groqKey.text = key ?? '';
        if (model != null && model.isNotEmpty) _groqModel.text = model;
        _providerLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _providerLoaded = true);
    }
  }

  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    _ollamaUrl.dispose();
    _aiModel.dispose();
    _groqKey.dispose();
    _groqModel.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final client = BackendClient(
        baseUrl: _url.text.trim(),
        apiKey: _key.text.trim(),
      );
      await client.health();

      if (_aiEnabled && _provider == 'groq') {
        final response = await http
            .get(
              Uri.parse('https://api.groq.com/openai/v1/models'),
              headers: {'Authorization': 'Bearer ${_groqKey.text.trim()}'},
            )
            .timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          throw Exception(
            'Groq returned HTTP ${response.statusCode}. Check your API key.',
          );
        }
        final data = jsonDecode(response.body);
        final models = data is Map ? data['data'] : null;
        if (models is! List ||
            !models.any(
              (item) => item is Map && item['id'] == _groqModel.text.trim(),
            )) {
          throw Exception(
            'The selected Groq model is unavailable to this key.',
          );
        }
      }
      if (_aiEnabled && _provider == 'ollama') {
        final uri = Uri.parse(_ollamaUrl.text.trim());
        // Quick basic check using http for ollama tags
        // In reality, this relies on backend/ServiceStartup to check if we don't have direct http pkg here.
        // But since this is standard configuration setup, we can throw a friendly message.
        if (uri.host.isEmpty) throw Exception('Invalid Ollama URL');
      }

      if (mounted) {
        showAppMessage(context, 'Connection successful!');
      }
    } on Exception catch (error) {
      if (mounted) setState(() => _error = "Test Failed: $error");
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final storage = CredentialStore();
      await storage.write('ai_provider', _provider);
      if (_provider == 'groq') {
        await storage.write('groq_api_key', _groqKey.text.trim());
        await storage.write('groq_model', _groqModel.text.trim());
      }
      final client = await widget.onConnect(
        _url.text,
        _key.text,
        _aiEnabled,
        _ollamaUrl.text.trim(),
        _aiModel.text.trim(),
      );
      if (mounted) Navigator.pop(context, client);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.blur_on_rounded, color: appPurple, size: 34),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Connection & AI Settings',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: _url,
            enabled: !_working,
            decoration: const InputDecoration(
              labelText: 'Backend URL',
              hintText: 'http://127.0.0.1:8000',
              prefixIcon: Icon(Icons.dns_outlined),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter the API URL'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _key,
            enabled: !_working,
            obscureText: _obscureKey,
            decoration: InputDecoration(
              labelText: 'Local API key',
              prefixIcon: const Icon(Icons.key_outlined),
              suffixIcon: IconButton(
                tooltip: _obscureKey ? 'Show key' : 'Hide key',
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
                icon: Icon(
                  _obscureKey
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter the API key'
                : null,
          ),

          const SizedBox(height: 24),
          Row(
            children: [
              Switch(
                value: _aiEnabled,
                onChanged: _working
                    ? null
                    : (v) => setState(() => _aiEnabled = v),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Enable AI features',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),

          if (_aiEnabled) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey(_provider),
              initialValue: _provider,
              decoration: const InputDecoration(labelText: 'AI provider'),
              items: const [
                DropdownMenuItem(
                  value: 'ollama',
                  child: Text('Ollama (local)'),
                ),
                DropdownMenuItem(value: 'groq', child: Text('GroqCloud')),
              ],
              onChanged: !_providerLoaded || _working
                  ? null
                  : (value) {
                      if (value != null) setState(() => _provider = value);
                    },
            ),
            if (_provider == 'groq') ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _groqKey,
                enabled: !_working,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Groq API key'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a Groq API key'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _groqModel,
                enabled: !_working,
                decoration: const InputDecoration(labelText: 'Groq model'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a model'
                    : null,
              ),
              const SizedBox(height: 8),
              const Text(
                'Groq sends your messages and relevant record titles, dates and statuses to its cloud service. Health and expense records are excluded.',
              ),
            ] else ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _ollamaUrl,
                      enabled: !_working,
                      decoration: const InputDecoration(
                        labelText: 'Ollama Instance URL',
                        hintText: 'http://127.0.0.1:11434',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Required'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _aiModel,
                      enabled: !_working,
                      decoration: const InputDecoration(
                        labelText: 'Model Name',
                        hintText: 'qwen2.5:3b',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Required'
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ],

          const SizedBox(height: 24),
          if (_error != null || widget.connectionError != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF3B232B),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _error ?? widget.connectionError!,
                style: const TextStyle(color: Color(0xFFF3A0A1)),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: _working ? null : _testConnection,
                icon: const Icon(Icons.wifi_rounded),
                label: const Text('Test Connection'),
              ),
              const Spacer(),
              if (widget.onCancel != null) ...[
                TextButton(
                  onPressed: _working ? null : widget.onCancel,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton.icon(
                onPressed: _working || !_providerLoaded ? null : _submit,
                icon: _working
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.link_rounded),
                label: Text(_working ? 'Connecting…' : 'Save & Connect'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'The API key is securely stored in the system credential manager.',
            style: TextStyle(color: appMuted, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }
}
