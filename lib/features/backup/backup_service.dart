import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/database.dart';

/// 把本地库打包成 zip：`shootlog.sqlite` + `meta.json`。
class BackupService {
  BackupService(this._db);

  final AppDatabase _db;

  Future<Uint8List> createArchive() async {
    // 先把 WAL 合并回主库，避免只拷到半份数据。
    await _db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');

    final directory = await getApplicationDocumentsDirectory();
    final file = File(p.join(directory.path, 'shootlog.sqlite'));
    if (!await file.exists()) {
      throw const FileSystemException('找不到本地数据库');
    }

    final dbBytes = await file.readAsBytes();
    final meta = jsonEncode({
      'schemaVersion': _db.schemaVersion,
      'appVersion': '1.0.0',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final metaBytes = utf8.encode(meta);

    final archive = Archive()
      ..addFile(ArchiveFile('shootlog.sqlite', dbBytes.length, dbBytes))
      ..addFile(ArchiveFile('meta.json', metaBytes.length, metaBytes));

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  String archiveName({String prefix = ''}) {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${prefix}shootlog-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.zip';
  }
}
