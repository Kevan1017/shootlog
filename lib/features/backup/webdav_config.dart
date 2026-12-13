import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// WebDAV 云盘配置。`baseUrl` 是备份目录地址，始终以 `/` 结尾。
class WebDavConfig {
  const WebDavConfig({
    required this.baseUrl,
    required this.username,
    required this.password,
    this.enabled = true,
  });

  static const defaultBaseUrl = 'https://dav.jianguoyun.com/dav/';

  /// 备份统一放在配置目录下的这个子目录里，避免和云盘里的其他文件混在一起。
  static const backupFolder = 'shootlog';

  final String baseUrl;
  final String username;
  final String password;

  /// 云盘备份开关；关闭后不上传、自动备份也不把云盘当目标。
  final bool enabled;

  String get host => Uri.tryParse(baseUrl)?.host ?? baseUrl;

  WebDavConfig withEnabled(bool value) => WebDavConfig(
    baseUrl: baseUrl,
    username: username,
    password: password,
    enabled: value,
  );

  /// 实际读写备份的目录：配置填云盘目录，备份落在其下的 `shootlog/`。
  /// 已经填到 `shootlog/` 时不再重复嵌套。
  String get backupFolderUrl {
    final url = normalized().baseUrl;
    final segments = (Uri.tryParse(url)?.pathSegments ?? const <String>[])
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (segments.isNotEmpty && segments.last == backupFolder) return url;
    return '$url$backupFolder/';
  }

  WebDavConfig normalized() {
    var url = baseUrl.trim();
    if (!url.endsWith('/')) {
      url = '$url/';
    }
    return WebDavConfig(
      baseUrl: url,
      username: username.trim(),
      password: password,
      enabled: enabled,
    );
  }

  bool get isValid =>
      baseUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;
}

abstract class WebDavConfigStore {
  Future<WebDavConfig?> read();
  Future<void> write(WebDavConfig config);
  Future<void> clear();
}

class SecureWebDavConfigStore implements WebDavConfigStore {
  SecureWebDavConfigStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _urlKey = 'shootlog.webdav_url';
  static const _userKey = 'shootlog.webdav_user';
  static const _passwordKey = 'shootlog.webdav_password';
  static const _enabledKey = 'shootlog.webdav_enabled';

  final FlutterSecureStorage _storage;

  @override
  Future<WebDavConfig?> read() async {
    final baseUrl = await _storage.read(key: _urlKey);
    final username = await _storage.read(key: _userKey);
    final password = await _storage.read(key: _passwordKey);
    if (baseUrl == null || username == null || password == null) {
      return null;
    }
    final enabled = await _storage.read(key: _enabledKey);
    return WebDavConfig(
      baseUrl: baseUrl,
      username: username,
      password: password,
      enabled: enabled != '0',
    );
  }

  @override
  Future<void> write(WebDavConfig config) async {
    final normalized = config.normalized();
    await _storage.write(key: _urlKey, value: normalized.baseUrl);
    await _storage.write(key: _userKey, value: normalized.username);
    await _storage.write(key: _passwordKey, value: normalized.password);
    await _storage.write(key: _enabledKey, value: normalized.enabled ? '1' : '0');
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _urlKey);
    await _storage.delete(key: _userKey);
    await _storage.delete(key: _passwordKey);
    await _storage.delete(key: _enabledKey);
  }
}
