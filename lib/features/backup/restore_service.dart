import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../core/database/database.dart';

class RestorePreview {
  const RestorePreview({required this.dbBytes, required this.createdAt});

  final Uint8List dbBytes;
  final DateTime? createdAt;
}

class RestoreException implements Exception {
  const RestoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 校验备份 zip，恢复时先写入暂存文件，下次启动前再替换本地库。
///
/// 不在运行中直接替换/关闭数据库：drift 的连接跑在后台 isolate，
/// 真机上 close() 可能长时间不返回，且替换文件需要先断开所有连接。
class RestoreService {
  RestoreService(this._db, {Future<Directory> Function()? documentsDir})
    : _documentsDir = documentsDir ?? getApplicationDocumentsDirectory;

  final AppDatabase _db;
  final Future<Directory> Function() _documentsDir;

  static const _dbEntryName = 'shootlog.sqlite';
  static const _metaEntryName = 'meta.json';
  static const _dbFileName = 'shootlog.sqlite';
  static const _stagingName = 'shootlog.restore.tmp';

  /// 服务器上传上限 200 MB，留出余量后仍可拒绝异常大的文件。
  static const maxArchiveBytes = 300 << 20;

  Future<RestorePreview> inspect(
    List<int> zipBytes, {
    String? expectedSha256,
  }) async {
    if (zipBytes.length > maxArchiveBytes) {
      throw const RestoreException('备份文件超过大小限制，无法恢复');
    }
    if (expectedSha256 != null &&
        expectedSha256.isNotEmpty &&
        sha256.convert(zipBytes).toString() != expectedSha256.toLowerCase()) {
      throw const RestoreException('备份文件校验失败（SHA-256 不一致）');
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes, verify: true);
    } catch (_) {
      throw const RestoreException('备份文件已损坏，无法恢复');
    }

    final dbEntry = archive.findFile(_dbEntryName);
    final metaEntry = archive.findFile(_metaEntryName);
    if (dbEntry == null ||
        metaEntry == null ||
        !dbEntry.isFile ||
        !metaEntry.isFile) {
      throw const RestoreException('备份内容不完整，无法恢复');
    }

    final Map<String, dynamic> meta;
    try {
      meta = jsonDecode(utf8.decode(metaEntry.content)) as Map<String, dynamic>;
    } catch (_) {
      throw const RestoreException('备份内容不完整，无法恢复');
    }
    final version = meta['schemaVersion'];
    if (version is! int) {
      throw const RestoreException('备份内容不完整，无法恢复');
    }
    final current = _db.schemaVersion;
    final canMigrate =
        version >= AppDatabase.firstMigratableSchemaVersion &&
        version < current;
    if (version != current && !canMigrate) {
      throw RestoreException(
        '备份版本（$version）与当前 App（$current）不一致，暂不支持恢复',
      );
    }

    var dbBytes = dbEntry.content;
    await _validateSqlite(dbBytes, expectedVersion: version);
    if (version != current) {
      dbBytes = await _migrateToCurrent(dbBytes);
    }

    return RestorePreview(
      dbBytes: dbBytes,
      createdAt: DateTime.tryParse('${meta['createdAt'] ?? ''}'),
    );
  }

  Future<Uint8List> _migrateToCurrent(Uint8List bytes) async {
    final tmp = File(
      p.join(
        Directory.systemTemp.path,
        'shootlog_restore_migrate_${DateTime.now().microsecondsSinceEpoch}.sqlite',
      ),
    );
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      final db = AppDatabase(NativeDatabase(tmp));
      try {
        // 共用本地库同一份 onUpgrade 顺序迁移，避免两处 SQL 漂移。
        await db.customSelect('SELECT 1').get();
        await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
      } finally {
        await db.close();
      }
      return await tmp.readAsBytes();
    } catch (_) {
      throw const RestoreException('备份里的数据库已损坏，无法恢复');
    } finally {
      for (final suffix in ['', '-wal', '-shm']) {
        final file = File('${tmp.path}$suffix');
        if (await file.exists()) await file.delete();
      }
    }
  }

  Future<void> _validateSqlite(
    Uint8List bytes, {
    required int expectedVersion,
  }) async {
    if (bytes.length < 100 ||
        String.fromCharCodes(bytes.sublist(0, 16)) != 'SQLite format 3\u0000') {
      throw const RestoreException('备份里的数据库已损坏，无法恢复');
    }

    final tmp = File(
      p.join(
        Directory.systemTemp.path,
        'shootlog_restore_${DateTime.now().microsecondsSinceEpoch}.sqlite',
      ),
    );
    await tmp.writeAsBytes(bytes, flush: true);

    final raw = sqlite3.open(tmp.path);
    try {
      final version = raw.select('PRAGMA user_version').first.values.first;
      if (version != expectedVersion) {
        throw const RestoreException('备份里的数据库版本与当前 App 不一致，无法恢复');
      }
      final check = raw.select('PRAGMA quick_check').first.values.first;
      if (check != 'ok') {
        throw const RestoreException('备份里的数据库已损坏，无法恢复');
      }
    } on RestoreException {
      rethrow;
    } catch (_) {
      throw const RestoreException('备份里的数据库已损坏，无法恢复');
    } finally {
      raw.close();
      for (final suffix in ['', '-wal', '-shm']) {
        final file = File('${tmp.path}$suffix');
        if (await file.exists()) await file.delete();
      }
    }
  }

  /// 把备份库写入暂存文件；真正的替换在下次启动前由
  /// [completePendingRestore] 完成。
  Future<void> apply(RestorePreview preview) async {
    final dir = await _documentsDir();
    final staging = File(p.join(dir.path, _stagingName));
    try {
      await staging.writeAsBytes(preview.dbBytes, flush: true);
    } on FileSystemException {
      throw const RestoreException('写入本地数据库失败，请检查存储空间');
    }
  }

  /// 在数据库打开前把暂存库替换为本地库。
  ///
  /// 由 `main()` 在 `runApp` 之前调用；失败时保留旧库并清掉暂存文件，
  /// 保证 App 仍能正常启动。
  static Future<void> completePendingRestore({
    Future<Directory> Function()? documentsDir,
  }) async {
    try {
      final dir = await (documentsDir ?? getApplicationDocumentsDirectory)();
      final staging = File(p.join(dir.path, _stagingName));
      if (!await staging.exists()) return;

      final dbFile = File(p.join(dir.path, _dbFileName));
      try {
        // 旧库可能处于 WAL 模式，不先删掉会把旧 WAL 应用到新库上。
        for (final suffix in ['-wal', '-shm']) {
          final file = File('${dbFile.path}$suffix');
          if (await file.exists()) await file.delete();
        }
        await staging.rename(dbFile.path);
      } on FileSystemException {
        await staging.delete();
      }
    } catch (_) {
      // 启动阶段不能因为恢复失败而崩溃。
    }
  }
}
