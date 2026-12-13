import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shootlog/features/backup/auto_backup_settings.dart';

void main() {
  late Directory dir;
  late FileAutoBackupSettingsStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('shootlog_auto_backup_');
    store = FileAutoBackupSettingsStore(documentsDir: () async => dir);
  });

  tearDown(() => dir.delete(recursive: true));

  test('文件不存在时返回默认值（关闭）', () async {
    final settings = await store.read();

    expect(settings.enabled, isFalse);
    expect(settings.serverEnabled, isTrue);
    expect(settings.lastSuccessAt, isNull);
    expect(settings.lastFailure, isEmpty);
    expect(settings.fingerprint, isEmpty);
  });

  test('云端备份开关默认开启且写入后原样读回', () async {
    final saved = AutoBackupSettings.empty
        .withEnabled(true)
        .withServerEnabled(false);

    await store.write(saved);
    final settings = await store.read();

    expect(settings.enabled, isTrue);
    expect(settings.serverEnabled, isFalse);
  });

  test('旧版本文件缺少 serverEnabled 时按开启处理', () async {
    await File(p.join(dir.path, FileAutoBackupSettingsStore.fileName))
        .writeAsString('{"enabled": true, "fingerprint": "abc"}');

    final settings = await store.read();

    expect(settings.enabled, isTrue);
    expect(settings.serverEnabled, isTrue);
    expect(settings.fingerprint, 'abc');
  });

  test('写入后原样读回', () async {
    final saved = AutoBackupSettings.empty
        .withEnabled(true)
        .markSuccess(DateTime(2026, 12, 13, 14, 20), 'abc123');

    await store.write(saved);
    final settings = await store.read();

    expect(settings.enabled, isTrue);
    expect(settings.lastSuccessAt, DateTime(2026, 12, 13, 14, 20));
    expect(settings.fingerprint, 'abc123');
    expect(settings.lastFailure, isEmpty);
  });

  test('失败信息独立于成功记录保留', () async {
    final saved = AutoBackupSettings.empty
        .withEnabled(true)
        .markSuccess(DateTime(2026, 12, 13, 14, 20), 'abc123')
        .markFailure('连接超时');

    await store.write(saved);
    final settings = await store.read();

    expect(settings.enabled, isTrue);
    expect(settings.lastSuccessAt, DateTime(2026, 12, 13, 14, 20));
    expect(settings.fingerprint, 'abc123');
    expect(settings.lastFailure, '连接超时');
  });

  test('文件内容损坏时按默认值处理', () async {
    await File(p.join(dir.path, FileAutoBackupSettingsStore.fileName))
        .writeAsString('not json');

    final settings = await store.read();

    expect(settings.enabled, isFalse);
    expect(settings.fingerprint, isEmpty);
  });

  test('缺少字段时按默认值补齐', () async {
    await File(p.join(dir.path, FileAutoBackupSettingsStore.fileName))
        .writeAsString('{"enabled": true}');

    final settings = await store.read();

    expect(settings.enabled, isTrue);
    expect(settings.lastSuccessAt, isNull);
    expect(settings.lastFailure, isEmpty);
    expect(settings.fingerprint, isEmpty);
  });
}
