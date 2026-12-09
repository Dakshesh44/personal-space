import 'dart:convert';

import 'package:http/http.dart' as http;

class BackendClient {
  BackendClient({required this.baseUrl, required this.apiKey});

  final String baseUrl;
  final String apiKey;

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(
      '${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/api/v1/$path',
    );
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json'
      ..headers['x-api-key'] = apiKey;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final client = http.Client();
    try {
      final streamed = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      dynamic decoded;
      if (response.body.isNotEmpty) {
        try {
          decoded = jsonDecode(response.body);
        } on FormatException {
          throw const BackendException('The backend returned invalid JSON.');
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = decoded is Map<String, dynamic>
            ? decoded['detail']?.toString()
            : null;
        throw BackendException(
          detail ?? 'Backend request failed (${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }
      return decoded;
    } on BackendException {
      rethrow;
    } on http.ClientException {
      throw const BackendException(
        'Cannot reach the backend. Check its address and that the API is running.',
      );
    } on FormatException {
      throw const BackendException('The backend address is invalid.');
    } on Exception catch (error) {
      if (error is BackendException) rethrow;
      throw BackendException('Backend request failed: $error');
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> health() async {
    final result = await _request('GET', 'health');
    if (result is! Map<String, dynamic> ||
        result['status'] != 'ok' ||
        result['service'] != 'personal-space-local') {
      throw const BackendException(
        'The service at this address is not the Personal Space backend.',
        statusCode: 404,
      );
    }
    return result;
  }

  Future<Map<String, dynamic>> readiness() async {
    final result = await _request('GET', 'health/ready');
    if (result is! Map<String, dynamic> ||
        result['status'] != 'ok' ||
        result['database'] != 'ok') {
      throw const BackendException(
        'The backend is responding but the database is not ready.',
      );
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> list(String resource) async {
    final result = await _request('GET', resource);
    if (result is! List) {
      throw const BackendException('The backend returned an invalid list.');
    }
    final records = <Map<String, dynamic>>[];
    for (final record in result) {
      if (record is! Map) {
        throw const BackendException('The backend returned an invalid record.');
      }
      records.add(Map<String, dynamic>.from(record));
    }
    return records;
  }

  Future<Map<String, dynamic>> get(String resource) async =>
      _asRecord(await _request('GET', resource));

  Future<Map<String, dynamic>> create(
    String resource,
    Map<String, dynamic> values,
  ) async {
    return _asRecord(await _request('POST', resource, body: values));
  }

  Future<Map<String, dynamic>> update(
    String resource,
    String id,
    Map<String, dynamic> changes,
  ) async {
    return _asRecord(
      await _request(
        'PATCH',
        '$resource/${Uri.encodeComponent(id)}',
        body: changes,
      ),
    );
  }

  Future<void> delete(String resource, String id) async {
    await _request('DELETE', '$resource/${Uri.encodeComponent(id)}');
  }

  Future<void> clearDistractions() async {
    await _request('DELETE', 'distractions');
  }

  Future<Map<String, dynamic>> activitySummary({
    required String start,
    required String end,
    String? browser,
    String? profileId,
    String? category,
  }) async {
    final query = <String, String>{
      'start': start,
      'end': end,
      'timezone_offset_minutes': '${DateTime.now().timeZoneOffset.inMinutes}',
      if (browser != null && browser != 'all') 'browser': browser,
      if (profileId != null && profileId != 'all') 'profile_id': profileId,
      if (category != null && category != 'all') 'category': category,
    };
    return _asRecord(
      await _request(
        'GET',
        'activity/summary?${Uri(queryParameters: query).query}',
      ),
    );
  }

  Future<void> setActivityCategory(
    String kind,
    String value,
    String category,
  ) async {
    await _request(
      'PUT',
      'activity/categories',
      body: {'kind': kind, 'value': value, 'category': category},
    );
  }

  Future<void> resetActivityCategory(String kind, String value) async {
    final query = Uri(queryParameters: {'kind': kind, 'value': value}).query;
    await _request('DELETE', 'activity/categories?$query');
  }

  Future<bool> browserTrackingEnabled() async {
    final response = _asRecord(
      await _request('GET', 'browser-activity/control'),
    );
    return response['enabled'] == true;
  }

  Future<void> setBrowserTrackingEnabled(bool enabled) async {
    await _request(
      'PUT',
      'browser-activity/control',
      body: {'enabled': enabled},
    );
  }

  Future<void> clearBrowserActivity() async {
    await _request('DELETE', 'browser-activity');
  }

  Future<Map<String, dynamic>> dismissReminder(String id) async => _asRecord(
    await _request('POST', 'reminders/${Uri.encodeComponent(id)}/dismiss'),
  );

  Future<Map<String, dynamic>> snoozeReminder(
    String id, {
    int minutes = 10,
  }) async => _asRecord(
    await _request(
      'POST',
      'reminders/${Uri.encodeComponent(id)}/snooze?minutes=$minutes',
    ),
  );

  Future<List<Map<String, dynamic>>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    final result = await _request(
      'GET',
      'search?q=${Uri.encodeQueryComponent(trimmed)}&limit=50',
    );
    if (result is! List) {
      throw const BackendException(
        'The backend returned invalid search results.',
      );
    }
    final records = <Map<String, dynamic>>[];
    for (final record in result) {
      if (record is! Map) {
        throw const BackendException(
          'The backend returned an invalid search record.',
        );
      }
      records.add(Map<String, dynamic>.from(record));
    }
    return records;
  }

  Future<Map<String, dynamic>> goalProgress(
    String goalId, {
    DateTime? today,
  }) async {
    final localToday = today?.toLocal() ?? DateTime.now();
    final date =
        '${localToday.year.toString().padLeft(4, '0')}-'
        '${localToday.month.toString().padLeft(2, '0')}-'
        '${localToday.day.toString().padLeft(2, '0')}';
    return _asRecord(
      await _request(
        'GET',
        'goals/${Uri.encodeComponent(goalId)}/progress?today=$date',
      ),
    );
  }

  Future<Map<String, dynamic>> goalOverview(String goalId) async => _asRecord(
    await _request('GET', 'goals/${Uri.encodeComponent(goalId)}/overview'),
  );

  Future<Map<String, dynamic>> generateRoadmap(
    Map<String, dynamic> values,
  ) async =>
      _asRecord(await _request('POST', 'roadmaps/generate', body: values));

  Future<Map<String, dynamic>> recordGoalActivity(
    String goalId, {
    required String activity,
    required DateTime occurredAt,
    required int durationMinutes,
    required String category,
  }) async {
    final local = occurredAt.toLocal();
    final activityDate =
        '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    return _asRecord(
      await _request(
        'POST',
        'goals/${Uri.encodeComponent(goalId)}/activities',
        body: {
          'activity': activity,
          'activity_date': activityDate,
          'occurred_at': occurredAt.toUtc().toIso8601String(),
          'duration_minutes': durationMinutes,
          'category': category,
        },
      ),
    );
  }

  Future<Map<String, dynamic>> askAI(String question) async {
    return _asRecord(
      await _request(
        'POST',
        'ai/ask',
        body: {'question': question, 'max_records': 50},
      ),
    );
  }

  Future<Map<String, dynamic>> interpretAI(String question) async {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final time =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    return _asRecord(
      await _request(
        'POST',
        'ai/interpret',
        body: {
          'question': question,
          'local_date': date,
          'local_time': time,
          'max_records': 50,
        },
      ),
    );
  }

  Future<Map<String, dynamic>> applyAIActions(
    List<Map<String, dynamic>> items,
  ) async {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final time =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    return _asRecord(
      await _request(
        'POST',
        'ai/apply',
        body: {
          'items': items,
          'local_date': date,
          'local_time': time,
          'confirmed': true,
        },
      ),
    );
  }

  Future<Map<String, dynamic>> planTomorrow() async {
    return _asRecord(
      await _request(
        'POST',
        'ai/plan-tomorrow',
        body: {'question': 'Plan tomorrow', 'max_records': 50},
      ),
    );
  }

  Future<Map<String, dynamic>> createCheckIn({
    String? goalId,
    String? roadmapItemId,
    String? taskId,
    required String result,
    required int progressPercent,
    String? reason,
    String? note,
  }) async {
    final now = DateTime.now();
    final day =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    return _asRecord(
      await _request(
        'POST',
        'check-ins',
        body: {
          ...?(goalId == null ? null : {'goal_id': goalId}),
          ...?(roadmapItemId == null
              ? null
              : {'roadmap_item_id': roadmapItemId}),
          'date': day,
          'result': result,
          'progress_percent': progressPercent,
          if (reason?.trim().isNotEmpty == true) 'reason': reason!.trim(),
          if (note?.trim().isNotEmpty == true) 'note': note!.trim(),
        },
      ),
    );
  }

  Future<Map<String, dynamic>> createFocusSession({
    required String subject,
    required DateTime startedAt,
    required DateTime endedAt,
    required int durationMinutes,
    String? goalId,
    String? roadmapItemId,
    String? taskId,
  }) async => _asRecord(
    await _request(
      'POST',
      'focus/sessions',
      body: {
        'subject': subject,
        'started_at': startedAt.toUtc().toIso8601String(),
        'ended_at': endedAt.toUtc().toIso8601String(),
        'duration_minutes': durationMinutes,
        'notes': 'Focus timer session',
        ...?(goalId == null ? null : {'goal_id': goalId}),
        ...?(roadmapItemId == null ? null : {'roadmap_item_id': roadmapItemId}),
        ...?(taskId == null ? null : {'task_id': taskId}),
      },
    ),
  );

  Future<Map<String, dynamic>> weeklyReview(DateTime weekStart) async {
    final local = weekStart.toLocal();
    final day =
        '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    return _asRecord(await _request('GET', 'analytics/weekly/$day'));
  }

  Future<Map<String, dynamic>> orchestrateAI({
    required String message,
    required String sessionId,
    String? pageContext,
  }) async {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return _asRecord(
      await _request(
        'POST',
        'ai/orchestrate',
        body: {
          'message': message,
          'session_id': sessionId,
          ...?(pageContext == null ? null : {'page_context': pageContext}),
          'local_date': date,
          'local_time': time,
        },
      ),
    );
  }

  Future<Map<String, dynamic>> studyDashboard({int days = 28}) async =>
      _asRecord(await _request('GET', 'analytics/study-dashboard?days=$days'));

  // ── Subtasks ──────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> listSubtasks(String taskId) async {
    final result = await _request(
      'GET',
      'tasks/${Uri.encodeComponent(taskId)}/subtasks',
    );
    if (result is! List) return [];
    return [
      for (final r in result)
        if (r is Map) Map<String, dynamic>.from(r),
    ];
  }

  Future<Map<String, dynamic>> createSubtask(
    String taskId,
    Map<String, dynamic> values,
  ) async => _asRecord(
    await _request(
      'POST',
      'tasks/${Uri.encodeComponent(taskId)}/subtasks',
      body: values,
    ),
  );

  Future<Map<String, dynamic>> updateSubtask(
    String subtaskId,
    Map<String, dynamic> changes,
  ) async => _asRecord(
    await _request(
      'PATCH',
      'subtasks/${Uri.encodeComponent(subtaskId)}',
      body: changes,
    ),
  );

  Future<void> deleteSubtask(String subtaskId) async =>
      await _request('DELETE', 'subtasks/${Uri.encodeComponent(subtaskId)}');

  // ── Habits ────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> logHabit(String habitId, {String? note}) async =>
      _asRecord(
        await _request(
          'POST',
          'habits/${Uri.encodeComponent(habitId)}/logs',
          body: {
            'habit_id': habitId,
            'completed_at': DateTime.now().toUtc().toIso8601String(),
            if (note?.trim().isNotEmpty == true) 'note': note!.trim(),
          },
        ),
      );

  Future<List<Map<String, dynamic>>> habitLogs(String habitId) async {
    final result = await _request(
      'GET',
      'habits/${Uri.encodeComponent(habitId)}/logs',
    );
    if (result is! List) return [];
    return [
      for (final r in result)
        if (r is Map) Map<String, dynamic>.from(r),
    ];
  }

  Future<Map<String, dynamic>> habitStreak(String habitId) async => _asRecord(
    await _request('GET', 'habits/${Uri.encodeComponent(habitId)}/streak'),
  );

  // ── Exams & Topics ──────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> listTopics(String examId) async {
    final result = await _request(
      'GET',
      'exams/${Uri.encodeComponent(examId)}/topics',
    );
    if (result is! List) return [];
    return [
      for (final r in result)
        if (r is Map) Map<String, dynamic>.from(r),
    ];
  }

  Future<Map<String, dynamic>> createTopic(
    String examId,
    Map<String, dynamic> values,
  ) async => _asRecord(
    await _request(
      'POST',
      'exams/${Uri.encodeComponent(examId)}/topics',
      body: values,
    ),
  );

  Future<Map<String, dynamic>> updateTopic(
    String topicId,
    Map<String, dynamic> changes,
  ) async => _asRecord(
    await _request(
      'PATCH',
      'topics/${Uri.encodeComponent(topicId)}',
      body: changes,
    ),
  );

  Future<void> deleteTopic(String topicId) async =>
      await _request('DELETE', 'topics/${Uri.encodeComponent(topicId)}');

  Map<String, dynamic> _asRecord(dynamic result) {
    if (result is! Map) {
      throw const BackendException('The backend returned an invalid record.');
    }
    return Map<String, dynamic>.from(result);
  }
}

class BackendException implements Exception {
  const BackendException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
