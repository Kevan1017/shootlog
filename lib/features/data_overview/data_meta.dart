import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 设备本地的数据维护时间戳，存为文档目录下的 `data_meta.json`。
class DataMeta {
  const DataMeta({this.lastBackupAt, this.lastRestoreAt});

  static const empty = DataMeta();

  final DateTime? lastBackupAt;
  final DateTime? lastRestoreAt;

  Map<String, dynamic> toJson() => {
    'lastBackupAt': lastBackupAt?.toIso8601String(),
    'lastRestoreAt': lastRestoreAt?.toIso8601String(),
  };

  factory DataMeta.fromJson(Map<String, dynamic> json) {
    final backup = json['lastBackupAt'];
    final restore = json['lastRestoreAt'];
    return DataMeta(
      lastBackupAt: backup is String ? DateTime.tryParse(backup) : null,
      lastRestoreAt: restore is String ? DateTime.tryParse(restore) : null,
    );
  }
}

abstract class DataMetaStore {
  Future<DataMeta> read();

  Future<void> recordBackup(DateTime at);

  Future<void> recordRestore(DateTime at);
}

class FileDataMetaStore implements DataMetaStore {
  FileDataMetaStore({Future<Directory> Function()? documentsDir})
    : _documentsDir = documentsDir ?? getApplicationDocumentsDirectory;

  static const fileName = 'data_meta.json';

  final Future<Directory> Function() _documentsDir;

  Future<File> _file() async =>
      File(p.join((await _documentsDir()).path, fileName));

  @override
  Future<DataMeta> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return DataMeta.empty;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return DataMeta.empty;
      return DataMeta.fromJson(decoded);
    } catch (_) {
      return DataMeta.empty;
    }
  }

  @override
  Future<void> recordBackup(DateTime at) => _update(
    (current) => DataMeta(
      lastBackupAt: at,
      lastRestoreAt: current.lastRestoreAt,
    ),
  );

  @override
  Future<void> recordRestore(DateTime at) => _update(
    (current) => DataMeta(
      lastBackupAt: current.lastBackupAt,
      lastRestoreAt: at,
    ),
  );

  Future<void> _update(DataMeta Function(DataMeta current) change) async {
    try {
      final current = await read();
      final file = await _file();
      await file.writeAsString(jsonEncode(change(current).toJson()), flush: true);
    } catch (_) {
      // 时间戳只用于概况展示，写入失败不影响备份与恢复本身。
    }
  }
}
