import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ai_config.dart';

abstract class AiConfigStore {
  Future<AiConfig?> read();
  Future<void> write(AiConfig config);
  Future<void> clear();
}

class SecureAiConfigStore implements AiConfigStore {
  SecureAiConfigStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'shootlog.ai_config';

  final FlutterSecureStorage _storage;

  @override
  Future<AiConfig?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return AiConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(AiConfig config) =>
      _storage.write(key: _key, value: jsonEncode(config.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
