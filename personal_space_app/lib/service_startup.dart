import 'dart:io';
import 'backend_client.dart';
import 'credential_store.dart';

enum ServicePhase { checking, starting, healthy, failed }

class ServiceStatus {
  const ServiceStatus({
    this.phase = ServicePhase.checking,
    this.detail = 'Waiting to check',
  });

  final ServicePhase phase;
  final String detail;
}

class ServiceStartup {
  ServiceStartup({
    required this.client,
    required this.apiKey,
    required this.controller,
    required this.onStatusChanged,
    this.aiEnabled = false,
    Future<void> Function(Duration)? wait,
  }) : _wait = wait ?? _defaultWait;

  final BackendClient client;
  final String apiKey;
  final bool aiEnabled;
  final LocalServiceController controller;
  final void Function(String service, ServiceStatus status) onStatusChanged;
  final Future<void> Function(Duration) _wait;

  static Future<void> _defaultWait(Duration duration) =>
      Future<void>.delayed(duration);

  Future<void> start() async {
    final checks = <Future<void>>[_ensureBackend()];
    if (aiEnabled) {
      checks.add(_ensureOllama());
    } else {
      _setStatus('ollama', ServicePhase.failed, 'AI is disabled.');
    }
    await Future.wait(checks);
  }

  Future<void> _ensureBackend() async {
    _setStatus('backend', ServicePhase.checking, 'Checking local API');
    try {
      try {
        await controller.checkBackend(client);
      } on BackendException catch (error) {
        if (error.statusCode != null) rethrow;
        final uri = Uri.tryParse(client.baseUrl);
        final isManagedLocalApi =
            uri != null &&
            uri.scheme == 'http' &&
            const {'127.0.0.1', 'localhost', '::1'}.contains(uri.host) &&
            uri.port == 8000;
        if (!isManagedLocalApi) {
          throw BackendException(
            'Could not reach ${client.baseUrl}. Automatic backend startup '
            'only supports http://127.0.0.1:8000; update the backend URL or '
            'start the configured API manually.',
          );
        }
        _setStatus(
          'backend',
          ServicePhase.starting,
          'Starting the project backend',
        );
        await controller.startBackend(apiKey);
        await _waitForBackend();
      }
    } on Exception catch (error) {
      _setStatus('backend', ServicePhase.failed, _backendMessage(error));
      _setStatus(
        'database',
        ServicePhase.failed,
        'Database check could not complete',
      );
      return;
    }

    _setStatus('backend', ServicePhase.healthy, 'API responding');
    _setStatus('database', ServicePhase.checking, 'Checking database');
    try {
      await controller.checkDatabase(client);
      _setStatus('database', ServicePhase.healthy, 'Database ready');
    } on Exception catch (error) {
      _setStatus('database', ServicePhase.failed, error.toString());
    }
  }

  Future<void> _waitForBackend() async {
    Object? lastError;
    for (var attempt = 0; attempt < 45; attempt++) {
      await _wait(const Duration(seconds: 1));
      try {
        await controller.checkBackend(client);
        return;
      } on BackendException catch (error) {
        lastError = error;
        if (error.statusCode != null) {
          throw BackendException(
            error.statusCode == 401
                ? 'The backend rejected the saved API key. Reconnect with '
                      'PERSONAL_SPACE_LOCAL_API_KEY.'
                : 'The backend returned HTTP ${error.statusCode}. Check '
                      'the backend configuration and startup log.',
            statusCode: error.statusCode,
          );
        }
      } on Exception catch (error) {
        lastError = error;
      }
    }
    throw BackendException(
      'The backend did not become healthy within 45 seconds. Check that Java '
      'is installed and backend/target/personal-space-api.jar exists. To build '
      'the service, run mvn package from the backend folder. '
      'The automatic launch log is %LOCALAPPDATA%\\Personal Space\\logs\\'
      'backend-startup.log. Last check: $lastError',
    );
  }

  String _backendMessage(Exception error) {
    if (error is BackendException && error.statusCode == 409) {
      return error.message;
    }
    if (error is BackendException && error.statusCode == 401) {
      return 'The API key was rejected. Update the saved key to match '
          'PERSONAL_SPACE_LOCAL_API_KEY.';
    }
    if (error is BackendException &&
        error.statusCode != null &&
        error.statusCode != 503) {
      return 'The service at 127.0.0.1:8000 is not the expected Personal Space '
          'backend (HTTP ${error.statusCode}). Stop the conflicting service '
          'or configure the correct API.';
    }
    return error.toString();
  }

  Future<void> _ensureOllama() async {
    _setStatus('ollama', ServicePhase.checking, 'Checking Ollama');
    try {
      try {
        await controller.checkOllama();
      } on Exception {
        _setStatus('ollama', ServicePhase.starting, 'Starting local Ollama');
        await controller.startOllama();
        await _waitForOllama();
      }
      _setStatus('ollama', ServicePhase.healthy, 'Ollama API responding');
    } on Exception catch (error) {
      _setStatus(
        'ollama',
        ServicePhase.failed,
        '${error.toString()} Install Ollama for Windows, start it, and retry.',
      );
    }
  }

  Future<void> _waitForOllama() async {
    Object? lastError;
    for (var attempt = 0; attempt < 90; attempt++) {
      await _wait(const Duration(seconds: 1));
      try {
        await controller.checkOllama();
        return;
      } on Exception catch (error) {
        lastError = error;
      }
    }
    throw BackendException(
      'Ollama did not become healthy within 90 seconds. Start the Ollama '
      'application and verify its local API at 127.0.0.1:11434. '
      'Last check: $lastError',
    );
  }

  void _setStatus(String service, ServicePhase phase, String detail) {
    onStatusChanged(service, ServiceStatus(phase: phase, detail: detail));
  }
}

class LocalServiceController {
  LocalServiceController(this.credentials);

  final CredentialStore credentials;

  Future<void> checkBackend(BackendClient client) async {
    final health = await client.health();
    if (health['api_revision'] != '2') {
      throw const BackendException(
        'An older Personal Space backend is running. Close the older backend '
        'and reopen Personal Space to start the updated version.',
        statusCode: 409,
      );
    }
  }

  Future<void> checkDatabase(BackendClient client) async {
    await client.readiness();
  }

  Future<void> startBackend(String apiKey) async {
    final result = await credentials.startBackend(apiKey);
    final error = result['error']?.toString();
    if (error != null && error.isNotEmpty) throw BackendException(error);
  }

  Future<void> startOllama() async {
    final result = await credentials.startOllama();
    final error = result['error']?.toString();
    if (error != null && error.isNotEmpty) throw BackendException(error);
  }

  Future<void> checkOllama() async {
    final httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await httpClient
          .getUrl(Uri.parse('http://127.0.0.1:11434/api/tags'))
          .timeout(const Duration(seconds: 3));
      final response = await request.close().timeout(
        const Duration(seconds: 3),
      );
      await response.drain<void>();
      if (response.statusCode != HttpStatus.ok) {
        throw BackendException(
          'Ollama returned HTTP ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }
    } on BackendException {
      rethrow;
    } on Exception catch (error) {
      throw BackendException('Ollama is not responding: $error');
    } finally {
      httpClient.close(force: true);
    }
  }
}
