import 'package:flutter_test/flutter_test.dart';
import 'package:personal_space_app/backend_client.dart';
import 'package:personal_space_app/credential_store.dart';
import 'package:personal_space_app/service_startup.dart';

void main() {
  test('starts missing services and waits for API and database (AI OFF by default)', () async {
    final controller = _FakeServiceController()
      ..backendRunning = false
      ..ollamaRunning = false;
    final statuses = <String, ServiceStatus>{};
    final startup = ServiceStartup(
      client: BackendClient(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test-key'),
      apiKey: 'test-key',
      controller: controller,
      wait: (_) async {},
      onStatusChanged: (service, status) => statuses[service] = status,
    );

    await startup.start();

    expect(controller.backendStarts, 1);
    expect(controller.databaseChecks, 1);
    expect(controller.ollamaStarts, 0); // Should not start Ollama
    expect(statuses['backend']?.phase, ServicePhase.healthy);
    expect(statuses['database']?.phase, ServicePhase.healthy);
    expect(statuses['ollama']?.phase, ServicePhase.failed);
    expect(statuses['ollama']?.detail, 'AI is disabled.');
  });

  test('starts Ollama when AI is explicitly enabled', () async {
    final controller = _FakeServiceController()
      ..backendRunning = false
      ..ollamaRunning = false;
    final statuses = <String, ServiceStatus>{};
    final startup = ServiceStartup(
      client: BackendClient(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test-key'),
      apiKey: 'test-key',
      aiEnabled: true,
      controller: controller,
      wait: (_) async {},
      onStatusChanged: (service, status) => statuses[service] = status,
    );

    await startup.start();

    expect(controller.ollamaStarts, 1);
    expect(statuses['ollama']?.phase, ServicePhase.healthy);
  });

  test('reports failed-service status when AI enabled but Ollama fails', () async {
    final controller = _FakeServiceController()
      ..ollamaRunning = false
      ..ollamaStartError = 'Ollama is not installed.';
    final statuses = <String, ServiceStatus>{};
    final startup = ServiceStartup(
      client: BackendClient(baseUrl: 'http://127.0.0.1:8000', apiKey: 'test-key'),
      apiKey: 'test-key',
      aiEnabled: true,
      controller: controller,
      wait: (_) async {},
      onStatusChanged: (service, status) => statuses[service] = status,
    );

    await startup.start();

    expect(statuses['ollama']?.phase, ServicePhase.failed);
    expect(statuses['ollama']?.detail, contains('Ollama is not installed'));
  });
}

class _FakeServiceController implements LocalServiceController {
  bool backendRunning = true;
  bool ollamaRunning = true;
  String? ollamaStartError;
  int backendStarts = 0;
  int ollamaStarts = 0;
  int databaseChecks = 0;

  @override
  Future<void> checkBackend(BackendClient client) async {
    if (!backendRunning) throw const BackendException('API is not running.');
  }

  @override
  Future<void> checkDatabase(BackendClient client) async {
    databaseChecks++;
  }

  @override
  Future<void> checkOllama() async {
    if (!ollamaRunning) throw const BackendException('Ollama is not responding.');
  }

  @override
  Future<void> startBackend(String apiKey) async {
    expect(apiKey, 'test-key');
    backendStarts++;
    backendRunning = true;
  }

  @override
  Future<void> startOllama() async {
    ollamaStarts++;
    if (ollamaStartError != null) throw BackendException(ollamaStartError!);
    ollamaRunning = true;
  }

  @override
  CredentialStore get credentials => throw UnimplementedError('The fake service controller does not use storage.');
}
