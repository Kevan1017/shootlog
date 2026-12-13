import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 自动备份的设备本地设置，存为文档目录下的 `auto_backup.json`。
///
/// 不放进 Drift：开关属于设备偏好，放库会为了它升 schema 清库。
class AutoBackupSettings {
  const AutoBackupSettings({
    this.enabled = false,
    this.serverEnabled = true,
    this.lastSuccessAt,
    this.lastFailure = '',
    this.fingerprint = '',
  });

  static const empty = AutoBackupSettings();

  final bool enabled;

  /// 云端备份（自建服务器）开关；关闭后手动上传隐藏，自动备份不再上传服务器。
  final bool serverEnabled;
  final DateTime? lastSuccessAt;
  final String lastFailure;

  /// 上次成功备份时的数据指纹，用来判断数据有没有变化。
  final String fingerprint;

  AutoBackupSettings withEnabled(bool value) => AutoBackupSettings(
    enabled: value,
    serverEnabled: serverEnabled,
    lastSuccessAt: lastSuccessAt,
    lastFailure: lastFailure,
    fingerprint: fingerprint,
  );

  AutoBackupSettings withServerEnabled(bool value) => AutoBackupSettings(
    enabled: enabled,
    serverEnabled: value,
    lastSuccessAt: lastSuccessAt,
    lastFailure: lastFailure,
    fingerprint: fingerprint,
  );

  AutoBackupSettings markSuccess(DateTime at, String newFingerprint) =>
      AutoBackupSettings(
        enabled: enabled,
        serverEnabled: serverEnabled,
        lastSuccessAt: at,
        fingerprint: newFingerprint,
      );

  AutoBackupSettings markFailure(String message) => AutoBackupSettings(
    enabled: enabled,
    serverEnabled: serverEnabled,
    lastSuccessAt: lastSuccessAt,
    lastFailure: message,
    fingerprint: fingerprint,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'serverEnabled': serverEnabled,
    'lastSuccessAt': lastSuccessAt?.toIso8601String(),
    'lastFailure': lastFailure,
    'fingerprint': fingerprint,
  };

  factory AutoBackupSettings.fromJson(Map<String, dynamic> json) {
    final enabled = json['enabled'];
    final serverEnabled = json['serverEnabled'];
    final lastSuccessAt = json['lastSuccessAt'];
    final lastFailure = json['lastFailure'];
    final fingerprint = json['fingerprint'];
    return AutoBackupSettings(
      enabled: enabled is bool && enabled,
      serverEnabled: serverEnabled is bool ? serverEnabled : true,
      lastSuccessAt: lastSuccessAt is String
          ? DateTime.tryParse(lastSuccessAt)
          : null,
      lastFailure: lastFailure is String ? lastFailure : '',
      fingerprint: fingerprint is String ? fingerprint : '',
    );
  }
}

abstract class AutoBackupSettingsStore {
  Future<AutoBackupSettings> read();
  Future<void> write(AutoBackupSettings settings);
}

class FileAutoBackupSettingsStore implements AutoBackupSettingsStore {
  FileAutoBackupSettingsStore({Future<Directory> Function()? documentsDir})
    : _documentsDir = documentsDir ?? getApplicationDocumentsDirectory;

  static const fileName = 'auto_backup.json';

  final Future<Directory> Function() _documentsDir;

  Future<File> _file() async =>
      File(p.join((await _documentsDir()).path, fileName));

  @override
  Future<AutoBackupSettings> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return AutoBackupSettings.empty;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return AutoBackupSettings.empty;
      return AutoBackupSettings.fromJson(decoded);
    } catch (_) {
      // 文件损坏或不可读时按默认值处理，不影响 App 使用。
      return AutoBackupSettings.empty;
    }
  }

  @override
  Future<void> write(AutoBackupSettings settings) async {
    final file = await _file();
    await file.writeAsString(jsonEncode(settings.toJson()), flush: true);
  }
}
