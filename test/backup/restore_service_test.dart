import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/features/backup/restore_service.dart';
import 'package:sqlite3/sqlite3.dart';

Future<Uint8List> makeDbBytes(Directory dir) async {
  final file = File(p.join(dir.path, 'source.sqlite'));
  final db = AppDatabase(NativeDatabase(file));
  await db.customSelect('SELECT 1').get();
  await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
  await db.close();
  return file.readAsBytes();
}

Uint8List makeZip({required Uint8List dbBytes, Map<String, dynamic>? meta}) {
  final schemaVersion = AppDatabase(NativeDatabase.memory()).schemaVersion;
  final metaBytes = utf8.encode(
    jsonEncode(
      meta ??
          {
            'schemaVersion': schemaVersion,
            'appVersion': '1.0.0',
            'createdAt': '2026-12-13T09:00:00.000',
          },
    ),
  );
  final archive = Archive()
    ..addFile(ArchiveFile('shootlog.sqlite', dbBytes.length, dbBytes))
    ..addFile(ArchiveFile('meta.json', metaBytes.length, metaBytes));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

RestoreService serviceFor(Directory dir) => RestoreService(
  AppDatabase(NativeDatabase.memory()),
  documentsDir: () async => dir,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('正常备份通过校验，下次启动时覆盖本地库', () async {
    final dir = await Directory.systemTemp.createTemp('shootlog_restore_');
    addTearDown(() => dir.delete(recursive: true));

    final sourceBytes = await makeDbBytes(dir);
    final zip = makeZip(dbBytes: sourceBytes);

    final targetFile = File(p.join(dir.path, 'shootlog.sqlite'));
    final target = AppDatabase(NativeDatabase(targetFile));
    await target.customStatement('CREATE TABLE marker (x INTEGER)');
    await target.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');

    final service = RestoreService(target, documentsDir: () async => dir);
    final preview = await service.inspect(zip);
    await service.apply(preview);

    expect(await targetFile.readAsBytes(), isNot(sourceBytes));
    final staging = File(p.join(dir.path, 'shootlog.restore.tmp'));
    expect(await staging.exists(), isTrue);

    // 模拟下次启动：数据库尚未打开，先替换再打开。
    await target.close();
    await RestoreService.completePendingRestore(documentsDir: () async => dir);

    expect(await targetFile.readAsBytes(), sourceBytes);
    expect(await staging.exists(), isFalse);
    expect(await File('${targetFile.path}-wal').exists(), isFalse);
    expect(preview.createdAt, DateTime(2026, 12, 13, 9));
  });

  test('没有暂存库时启动不做任何事', () async {
    final dir = await Directory.systemTemp.createTemp('shootlog_restore_');
    addTearDown(() => dir.delete(recursive: true));

    final dbBytes = await makeDbBytes(dir);
    await File(
      p.join(dir.path, 'shootlog.sqlite'),
    ).writeAsBytes(dbBytes, flush: true);

    await RestoreService.completePendingRestore(documentsDir: () async => dir);

    expect(
      await File(p.join(dir.path, 'shootlog.sqlite')).readAsBytes(),
      dbBytes,
    );
  });

  test('缺少 meta.json 拒绝恢复', () async {
    final dir = await Directory.systemTemp.createTemp('shootlog_restore_');
    addTearDown(() => dir.delete(recursive: true));

    final dbBytes = await makeDbBytes(dir);
    final archive = Archive()
      ..addFile(ArchiveFile('shootlog.sqlite', dbBytes.length, dbBytes));
    final zip = Uint8List.fromList(ZipEncoder().encode(archive));

    await expectLater(
      serviceFor(dir).inspect(zip),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.message,
          'message',
          contains('不完整'),
        ),
      ),
    );
  });

  test('损坏的 zip 拒绝恢复', () async {
    final dir = await Directory.systemTemp.createTemp('shootlog_restore_');
    addTearDown(() => dir.delete(recursive: true));

    await expectLater(
      serviceFor(dir).inspect(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.message,
          'message',
          contains('损坏'),
        ),
      ),
    );
  });

  test('SHA-256 一致时通过，不一致时拒绝恢复', () async {
    final dir = await Directory.systemTemp.createTemp('shootlog_restore_');
    addTearDown(() => dir.delete(recursive: true));

    final dbBytes = await makeDbBytes(dir);
    final zip = makeZip(dbBytes: dbBytes);
    final digest = sha256.convert(zip).toString();

    final preview = await serviceFor(
      dir,
    ).inspect(zip, expectedSha256: digest);
    expect(preview.dbBytes, dbBytes);

    await expectLater(
      serviceFor(dir).inspect(zip, expectedSha256: 'deadbeef'),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.message,
          'message',
          contains('SHA-256'),
        ),
      ),
    );
  });

  test('备份 schemaVersion 不一致拒绝恢复', () async {
    final dir = await Directory.systemTemp.createTemp('shootlog_restore_');
    addTearDown(() => dir.delete(recursive: true));

    final dbBytes = await makeDbBytes(dir);
    final zip = makeZip(
      dbBytes: dbBytes,
      meta: {'schemaVersion': 11, 'appVersion': '1.0.0'},
    );

    await expectLater(
      serviceFor(dir).inspect(zip),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.message,
          'message',
          contains('不一致'),
        ),
      ),
    );
  });

  test('数据库 user_version 与 meta 不一致拒绝恢复', () async {
    final dir = await Directory.systemTemp.createTemp('shootlog_restore_');
    addTearDown(() => dir.delete(recursive: true));

    final dbBytes = await makeDbBytes(dir);
    final tampered = File(p.join(dir.path, 'tampered.sqlite'));
    await tampered.writeAsBytes(dbBytes, flush: true);
    final raw = sqlite3.open(tampered.path);
    raw.execute('PRAGMA user_version = 7');
    raw.close();

    final zip = makeZip(dbBytes: await tampered.readAsBytes());

    await expectLater(
      serviceFor(dir).inspect(zip),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.message,
          'message',
          contains('不一致'),
        ),
      ),
    );
  });
}
