import 'package:flutter/services.dart';

class CredentialStore {
  static const _channel = MethodChannel('com.personalspace/credential_store');

  Future<String?> read(String key) {
    return _channel.invokeMethod<String>('read', {'key': key});
  }

  Future<void> write(String key, String value) {
    return _channel.invokeMethod<void>('write', {'key': key, 'value': value});
  }

  Future<void> delete(String key) {
    return _channel.invokeMethod<void>('delete', {'key': key});
  }

  Future<Map<String, dynamic>> activeWindow() async {
    final value = await _channel.invokeMapMethod<String, dynamic>(
      'activeWindow',
    );
    return value ?? const {};
  }

  Future<void> scheduleReminder({
    required String id,
    required DateTime localStart,
    required String recurrence,
    DateTime? localEnd,
    int weekdayBit = 127,
  }) async {
    await _channel.invokeMethod<void>('scheduleReminder', {
      'id': id,
      'localStart': localStart.toIso8601String(),
      'recurrence': recurrence,
      'weekdayBit': weekdayBit,
      if (localEnd != null) 'localEnd': localEnd.toIso8601String(),
    });
  }

  Future<void> cancelReminder(String id) async {
    await _channel.invokeMethod<void>('cancelReminder', {'id': id});
  }

  Future<void> showNotification({
    required String title,
    required String body,
  }) async {
    await _channel.invokeMethod<void>('showNotification', {
      'title': title,
      'body': body,
    });
  }

  Future<void> closeReminderWakeup() async {
    await _channel.invokeMethod<void>('closeReminderWakeup');
  }

  Future<Map<String, dynamic>> startBackend(String apiKey) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'startBackend',
      {'apiKey': apiKey},
    );
    if (result == null) {
      throw const CredentialStoreException(
        'Windows could not start the backend.',
      );
    }
    return result;
  }

  Future<Map<String, dynamic>> startOllama() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'startOllama',
    );
    if (result == null) {
      throw const CredentialStoreException('Windows could not start Ollama.');
    }
    return result;
  }
}

class CredentialStoreException implements Exception {
  const CredentialStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}
