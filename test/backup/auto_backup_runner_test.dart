import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/backup/auto_backup_fingerprint.dart';
import 'package:shootlog/features/backup/auto_backup_runner.dart';
import 'package:shootlog/features/backup/auto_backup_scheduler.dart';
import 'package:shootlog/features/backup/auto_backup_settings.dart';
import 'package:shootlog/features/backup/backup_api.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'k@example.com',
  identity: 'k@example.com',
);

Map<String, dynamic> _itemJson({
  required int id,
  required String filename,
  required int createdAt,
  bool? auto,
}) => {
  'id': id,
  'filename': filename,
  'size': 1024,
  'sha256': 'sha-$id',
  'createdAt': createdAt,
  'auto': auto ?? filename.startsWith('auto-'),
};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late FileAutoBackupSettingsStore store;
  late AppDatabase db;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('shootlog_auto_runner_');
    store = FileAutoBackupSettingsStore(documentsDir: () async => dir);
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  BackupApi apiWith(MockClient client) => BackupApi(
    baseUrl: 'https://example.test',
    sessionStore: FakeSessionStore(_session),
    client: client,
  );

  AutoBackupRunner runnerWith({
    required BackupApi api,
    AutoBackupFingerprint? fingerprint,
    bool hasCloud = false,
    CloudArchiveUploader? uploadToCloud,
  }) => AutoBackupRunner(
    settingsStore: store,
    fingerprint: fingerprint ?? AutoBackupFingerprint(db),
    api: api,
    createArchive: () async => [1, 2, 3],
    archiveName: ({String prefix = ''}) => '${prefix}shootlog-test.zip',
    hasCloudTarget: hasCloud ? () async => true : null,
    uploadToCloud: uploadToCloud,
    now: () => DateTime(2026, 12, 13, 15),
  );

  test('数据有变化时上传自动备份并记录成功', () async {
    await store.write(const AutoBackupSettings(enabled: true));

    final api = apiWith(
      MockClient((request) async {
        if (request.method == 'POST') {
          final body = utf8.decode(request.bodyBytes, allowMalformed: true);
          expect(body, contains('filename="auto-shootlog-test.zip"'));
          return http.Response(
            jsonEncode(
              _itemJson(
                id: 1,
                filename: 'auto-shootlog-test.zip',
                createdAt: 1765000000,
              ),
            ),
            201,
          );
        }
        expect(request.method, 'GET');
        return http.Response(jsonEncode({'items': <dynamic>[]}), 200);
      }),
    );

    final result = await runnerWith(api: api).runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.uploaded);
    final saved = await store.read();
    expect(saved.enabled, isTrue);
    expect(saved.lastSuccessAt, DateTime(2026, 12, 13, 15));
    expect(saved.fingerprint, isNotEmpty);
    expect(saved.lastFailure, isEmpty);
  });

  test('数据未变化时跳过且不发请求', () async {
    final fingerprint = AutoBackupFingerprint(db);
    await store.write(
      AutoBackupSettings(
        enabled: true,
        fingerprint: await fingerprint.compute(),
      ),
    );

    var called = false;
    final api = apiWith(
      MockClient((_) async {
        called = true;
        return http.Response('{}', 500);
      }),
    );

    final result = await runnerWith(
      api: api,
      fingerprint: fingerprint,
    ).runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.skipped);
    expect(result.skipReason, AutoBackupSkipReason.unchanged);
    expect(called, isFalse);
  });

  test('开关关闭或未登录时跳过', () async {
    var called = false;
    final api = apiWith(
      MockClient((_) async {
        called = true;
        return http.Response('{}', 500);
      }),
    );

    final disabled = await runnerWith(api: api).runIfNeeded(loggedIn: true);
    expect(disabled.skipReason, AutoBackupSkipReason.disabled);

    await store.write(const AutoBackupSettings(enabled: true));
    final signedOut = await runnerWith(api: api).runIfNeeded(loggedIn: false);
    expect(signedOut.skipReason, AutoBackupSkipReason.notLoggedIn);
    expect(called, isFalse);
  });

  test('登录失效时记录失败原因', () async {
    await store.write(const AutoBackupSettings(enabled: true));

    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));

    final result = await runnerWith(api: api).runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.failed);
    expect(result.message, contains('登录状态已失效'));
    final saved = await store.read();
    expect(saved.lastFailure, '登录状态已失效');
    expect(saved.lastSuccessAt, isNull);
  });

  test('成功后只清理超量的最旧自动备份', () async {
    await store.write(const AutoBackupSettings(enabled: true));
    final deleted = <int>[];

    final api = apiWith(
      MockClient((request) async {
        if (request.method == 'POST') {
          return http.Response(
            jsonEncode(
              _itemJson(
                id: 99,
                filename: 'auto-shootlog-new.zip',
                createdAt: 2000,
              ),
            ),
            201,
          );
        }
        if (request.method == 'GET') {
          final items = [
            for (var i = 1; i <= 9; i++)
              _itemJson(
                id: i,
                filename: 'auto-shootlog-$i.zip',
                createdAt: 100 * i,
              ),
            _itemJson(id: 30, filename: 'shootlog-manual.zip', createdAt: 50),
          ];
          return http.Response(jsonEncode({'items': items}), 200);
        }
        expect(request.method, 'DELETE');
        deleted.add(int.parse(request.url.pathSegments.last));
        return http.Response('{"ok":true}', 200);
      }),
    );

    final result = await runnerWith(api: api).runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.uploaded);
    expect(deleted.toSet(), {1, 2, 3, 4});
  });

  test('按服务端 auto 标记清理，不依赖文件名前缀', () async {
    await store.write(const AutoBackupSettings(enabled: true));
    final deleted = <int>[];

    final api = apiWith(
      MockClient((request) async {
        if (request.method == 'POST') {
          return http.Response(
            jsonEncode(
              _itemJson(
                id: 99,
                filename: 'auto-shootlog-new.zip',
                createdAt: 2000,
              ),
            ),
            201,
          );
        }
        if (request.method == 'GET') {
          final items = [
            for (var i = 1; i <= 8; i++)
              _itemJson(
                id: i,
                filename: '2026120$i-000000-abcd.zip',
                createdAt: 100 * i,
                auto: true,
              ),
            _itemJson(id: 30, filename: 'shootlog-manual.zip', createdAt: 50),
          ];
          return http.Response(jsonEncode({'items': items}), 200);
        }
        expect(request.method, 'DELETE');
        deleted.add(int.parse(request.url.pathSegments.last));
        return http.Response('{"ok":true}', 200);
      }),
    );

    final result = await runnerWith(api: api).runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.uploaded);
    expect(deleted, [3, 2, 1]);
  });

  test('清理失败不影响本次备份成功', () async {
    await store.write(const AutoBackupSettings(enabled: true));

    final api = apiWith(
      MockClient((request) async {
        if (request.method == 'POST') {
          return http.Response(
            jsonEncode(
              _itemJson(
                id: 99,
                filename: 'auto-shootlog-new.zip',
                createdAt: 2000,
              ),
            ),
            201,
          );
        }
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'items': [
                for (var i = 1; i <= 9; i++)
                  _itemJson(
                    id: i,
                    filename: 'auto-shootlog-$i.zip',
                    createdAt: 100 * i,
                  ),
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 500);
      }),
    );

    final result = await runnerWith(api: api).runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.uploaded);
    final saved = await store.read();
    expect(saved.lastSuccessAt, DateTime(2026, 12, 13, 15));
    expect(saved.lastFailure, isEmpty);
  });

  test('未登录时即使配置云盘也跳过', () async {
    await store.write(const AutoBackupSettings(enabled: true));

    var serverCalled = false;
    final api = apiWith(
      MockClient((_) async {
        serverCalled = true;
        return http.Response('{}', 500);
      }),
    );
    final uploaded = <String>[];
    final runner = runnerWith(
      api: api,
      hasCloud: true,
      uploadToCloud: (bytes, filename) async => uploaded.add(filename),
    );

    final result = await runner.runIfNeeded(loggedIn: false);

    expect(result.outcome, AutoBackupOutcome.skipped);
    expect(result.skipReason, AutoBackupSkipReason.notLoggedIn);
    expect(uploaded, isEmpty);
    expect(serverCalled, isFalse);
  });

  test('关闭云端备份后只上传云盘', () async {
    await store.write(
      const AutoBackupSettings(enabled: true, serverEnabled: false),
    );

    var serverCalled = false;
    final api = apiWith(
      MockClient((_) async {
        serverCalled = true;
        return http.Response('{}', 500);
      }),
    );
    final uploaded = <String>[];
    final runner = runnerWith(
      api: api,
      hasCloud: true,
      uploadToCloud: (bytes, filename) async => uploaded.add(filename),
    );

    final result = await runner.runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.uploaded);
    expect(uploaded, ['auto-shootlog-test.zip']);
    expect(serverCalled, isFalse);
  });

  test('云端备份关闭且未配置云盘时跳过', () async {
    await store.write(
      const AutoBackupSettings(enabled: true, serverEnabled: false),
    );

    var called = false;
    final api = apiWith(
      MockClient((_) async {
        called = true;
        return http.Response('{}', 500);
      }),
    );

    final result = await runnerWith(api: api).runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.skipped);
    expect(result.skipReason, AutoBackupSkipReason.noTarget);
    expect(called, isFalse);
  });

  test('服务器和云盘都失败时记录失败且不更新成功时间', () async {
    await store.write(const AutoBackupSettings(enabled: true));

    final api = apiWith(MockClient((_) async => http.Response('{}', 500)));
    final runner = runnerWith(
      api: api,
      hasCloud: true,
      uploadToCloud: (bytes, filename) async {
        throw Exception('云盘写入失败');
      },
    );

    final result = await runner.runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.failed);
    final saved = await store.read();
    expect(saved.lastFailure, isNotEmpty);
    expect(saved.lastSuccessAt, isNull);
  });

  test('服务器失败但云盘成功时仍算成功', () async {
    await store.write(const AutoBackupSettings(enabled: true));

    final api = apiWith(MockClient((_) async => http.Response('{}', 500)));
    final runner = runnerWith(
      api: api,
      hasCloud: true,
      uploadToCloud: (bytes, filename) async {},
    );

    final result = await runner.runIfNeeded(loggedIn: true);

    expect(result.outcome, AutoBackupOutcome.uploaded);
    final saved = await store.read();
    expect(saved.lastFailure, isEmpty);
    expect(saved.lastSuccessAt, DateTime(2026, 12, 13, 15));
  });

  test('任务按提交顺序串行执行', () async {
    final runner = runnerWith(
      api: apiWith(MockClient((_) async => http.Response('{}', 500))),
    );
    final events = <String>[];

    final first = runner.runExclusive(() async {
      events.add('a-start');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      events.add('a-end');
    });
    final second = runner.runExclusive(() async {
      events.add('b-start');
    });

    await Future.wait([first, second]);

    expect(events, ['a-start', 'a-end', 'b-start']);
  });
}
