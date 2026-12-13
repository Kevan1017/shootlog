import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/backup/backup_api.dart';
import 'package:shootlog/features/backup/backup_page.dart';
import 'package:shootlog/features/backup/backup_providers.dart';
import 'package:shootlog/features/backup/backup_service.dart';
import 'package:shootlog/features/backup/local_files.dart';
import 'package:shootlog/features/backup/restore_service.dart';
import 'package:shootlog/features/backup/webdav_api.dart';
import 'package:shootlog/features/backup/webdav_config.dart';

import '../helpers/auth_fakes.dart';

class FakeWebDavConfigStore implements WebDavConfigStore {
  WebDavConfig? config;

  @override
  Future<WebDavConfig?> read() async => config;

  @override
  Future<void> write(WebDavConfig value) async => config = value;

  @override
  Future<void> clear() async => config = null;
}

class FakeLocalFileAccess implements LocalFileAccess {
  FakeLocalFileAccess({
    this.pick,
    this.needPermission = false,
    List<LocalBackupFile>? items,
  }) : items = items ?? [];

  PickedLocalBackup? pick;
  bool needPermission;
  bool settingsOpened = false;
  String? savedName;
  List<int>? savedBytes;
  final List<LocalBackupFile> items;
  final List<String> deleted = [];

  @override
  Future<bool> save({required String filename, required List<int> bytes}) async {
    if (needPermission) throw const StoragePermissionRequired();
    savedName = filename;
    savedBytes = bytes;
    return true;
  }

  @override
  Future<void> openStorageSettings() async => settingsOpened = true;

  @override
  Future<PickedLocalBackup?> pickZip() async => pick;

  @override
  Future<List<LocalBackupFile>> listBackups() async {
    if (needPermission) throw const StoragePermissionRequired();
    return List.of(items);
  }

  @override
  Future<void> deleteBackup(String name) async {
    if (needPermission) throw const StoragePermissionRequired();
    deleted.add(name);
    items.removeWhere((item) => item.name == name);
  }
}

class FakeBackupService implements BackupService {
  @override
  Future<Uint8List> createArchive() async => Uint8List.fromList([1, 2, 3]);

  @override
  String archiveName({String prefix = ''}) =>
      '${prefix}shootlog-20261213-090000.zip';
}

void main() {
  testWidgets('配置 WebDAV 后显示上传入口', (tester) async {
    final store = FakeWebDavConfigStore();
    final session = FakeSessionStore(
      const AuthSession(
        token: 'token-1',
        userId: 'k@example.com',
        identity: 'k@example.com',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: session,
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          sessionStoreProvider.overrideWithValue(session),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          webDavConfigStoreProvider.overrideWithValue(store),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    final configure = find.byKey(const Key('webdav_configure'));
    await tester.drag(find.byType(ListView).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.ensureVisible(configure);
    await tester.tap(configure);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('webdav_save')));
    await tester.pumpAndSettle();
    expect(find.text('请填写服务器地址、账号和应用密码'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('webdav_user')),
      'k@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('webdav_password')),
      'app-pass',
    );
    await tester.tap(find.byKey(const Key('webdav_save')));
    await tester.pumpAndSettle();

    expect(store.config, isNotNull);
    expect(store.config!.username, 'k@example.com');
    expect(store.config!.baseUrl, WebDavConfig.defaultBaseUrl);
    expect(find.textContaining('k@example.com'), findsOneWidget);
    expect(find.byKey(const Key('webdav_backup_now')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('恢复入口选择服务器备份后进入恢复确认并提示损坏', (tester) async {
    final session = FakeSessionStore(
      const AuthSession(
        token: 'token-1',
        userId: 'k@example.com',
        identity: 'k@example.com',
      ),
    );
    final local = FakeLocalFileAccess();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: session,
              client: MockClient((request) async {
                if (request.url.path == '/api/backups') {
                  return http.Response(
                    jsonEncode({
                      'items': [
                        {
                          'id': 1,
                          'filename': 'shootlog-20261213-090000.zip',
                          'size': 4096,
                          'sha256':
                              '9f64a747e1b97f131fabb6b447296c9b6f0201e79fb3c5356e6c77e89b6a806a',
                          'createdAt': 1765600000,
                          'auto': true,
                        },
                      ],
                    }),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                if (request.url.path == '/api/backups/1') {
                  return http.Response.bytes([1, 2, 3, 4], 200);
                }
                return http.Response('{}', 404);
              }),
            ),
          ),
          sessionStoreProvider.overrideWithValue(session),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          restoreServiceProvider.overrideWithValue(
            RestoreService(AppDatabase(NativeDatabase.memory())),
          ),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          backupServiceProvider.overrideWithValue(FakeBackupService()),
          localFileAccessProvider.overrideWithValue(local),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('restore_entry')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_entry')));
    await tester.pumpAndSettle();

    expect(find.text('shootlog-20261213-090000.zip'), findsOneWidget);
    expect(find.textContaining('· 自动备份'), findsOneWidget);

    await tester.tap(find.byKey(const Key('restore_server_1')));
    await tester.pumpAndSettle();

    expect(find.textContaining('覆盖当前全部数据'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm_restore')));
    await tester.pumpAndSettle();

    expect(local.savedName, startsWith('pre-restore-'));
    expect(find.text('备份文件已损坏，无法恢复'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('服务器备份 SHA-256 不一致时拒绝恢复', (tester) async {
    final session = FakeSessionStore(
      const AuthSession(
        token: 'token-1',
        userId: 'k@example.com',
        identity: 'k@example.com',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: session,
              client: MockClient((request) async {
                if (request.url.path == '/api/backups') {
                  return http.Response(
                    jsonEncode({
                      'items': [
                        {
                          'id': 1,
                          'filename': 'shootlog-20261213-090000.zip',
                          'size': 4,
                          'sha256': 'deadbeef',
                          'createdAt': 1765600000,
                        },
                      ],
                    }),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                if (request.url.path == '/api/backups/1') {
                  return http.Response.bytes([1, 2, 3, 4], 200);
                }
                return http.Response('{}', 404);
              }),
            ),
          ),
          sessionStoreProvider.overrideWithValue(session),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          restoreServiceProvider.overrideWithValue(
            RestoreService(AppDatabase(NativeDatabase.memory())),
          ),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          backupServiceProvider.overrideWithValue(FakeBackupService()),
          localFileAccessProvider.overrideWithValue(FakeLocalFileAccess()),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('restore_entry')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_server_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_restore')));
    await tester.pumpAndSettle();

    expect(find.text('备份文件校验失败（SHA-256 不一致）'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('未授权文件权限时当前数据无法留底，取消恢复', (tester) async {
    final session = FakeSessionStore(
      const AuthSession(
        token: 'token-1',
        userId: 'k@example.com',
        identity: 'k@example.com',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: session,
              client: MockClient((request) async {
                if (request.url.path == '/api/backups') {
                  return http.Response(
                    jsonEncode({
                      'items': [
                        {
                          'id': 1,
                          'filename': 'shootlog-20261213-090000.zip',
                          'size': 4,
                          'sha256': 'deadbeef',
                          'createdAt': 1765600000,
                        },
                      ],
                    }),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                return http.Response('{}', 404);
              }),
            ),
          ),
          sessionStoreProvider.overrideWithValue(session),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          restoreServiceProvider.overrideWithValue(
            RestoreService(AppDatabase(NativeDatabase.memory())),
          ),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          backupServiceProvider.overrideWithValue(FakeBackupService()),
          localFileAccessProvider.overrideWithValue(
            FakeLocalFileAccess(needPermission: true),
          ),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('restore_entry')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_server_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_restore')));
    await tester.pumpAndSettle();

    expect(find.text('需要文件权限'), findsOneWidget);
    expect(find.text('备份文件校验失败（SHA-256 不一致）'), findsNothing);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('云盘备份记录并入管理弹层，可删除云盘文件', (tester) async {
    const config = WebDavConfig(
      baseUrl: WebDavConfig.defaultBaseUrl,
      username: 'k@example.com',
      password: 'app-pass',
    );
    final backupUrl =
        'https://dav.jianguoyun.com/dav/shootlog/shootlog-20261213-090000.zip';
    final xml =
        '<?xml version="1.0" encoding="utf-8"?>'
        '<d:multistatus xmlns:d="DAV:">'
        '<d:response><d:href>${config.backupFolderUrl}</d:href></d:response>'
        '<d:response><d:href>$backupUrl</d:href>'
        '<d:propstat><d:prop>'
        '<d:getcontentlength>4096</d:getcontentlength>'
        '<d:getlastmodified>'
        '${HttpDate.format(DateTime.utc(2026, 12, 13, 9))}'
        '</d:getlastmodified>'
        '</d:prop></d:propstat></d:response>'
        '</d:multistatus>';
    final deleted = <String>[];
    final client = MockClient((request) async {
      if (request.method == 'PROPFIND') {
        return http.Response(xml, 207);
      }
      if (request.method == 'DELETE') {
        deleted.add(request.url.toString());
        return http.Response('', 204);
      }
      return http.Response('', 404);
    });
    final session = FakeSessionStore(
      const AuthSession(
        token: 'token-1',
        userId: 'k@example.com',
        identity: 'k@example.com',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: session,
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          sessionStoreProvider.overrideWithValue(session),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          webDavConfigStoreProvider.overrideWithValue(
            FakeWebDavConfigStore()..config = config,
          ),
          webDavApiProvider.overrideWithValue(
            (value) => WebDavApi(config: value, client: client),
          ),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('云盘备份记录'), findsNothing);
    final manage = find.byKey(const Key('webdav_manage'));
    await tester.ensureVisible(manage);
    await tester.tap(manage);
    await tester.pumpAndSettle();

    expect(find.text('云盘备份管理'), findsOneWidget);
    expect(find.text('shootlog-20261213-090000.zip'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('webdav_menu_$backupUrl')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('webdav_delete_$backupUrl')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_delete_backup')));
    await tester.pumpAndSettle();

    expect(deleted, [backupUrl]);
    expect(find.text('已删除'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('保存到手机直接写入拾光文件夹并提示成功', (tester) async {
    final local = FakeLocalFileAccess();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: FakeSessionStore(),
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          backupServiceProvider.overrideWithValue(FakeBackupService()),
          localFileAccessProvider.overrideWithValue(local),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('local_backup_now')));
    await tester.pumpAndSettle();

    expect(local.savedName, 'shootlog-20261213-090000.zip');
    expect(local.savedBytes, [1, 2, 3]);
    expect(find.text('已保存到「拾光」'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('未开启所有文件访问权限时引导去设置', (tester) async {
    final local = FakeLocalFileAccess(needPermission: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: FakeSessionStore(),
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          backupServiceProvider.overrideWithValue(FakeBackupService()),
          localFileAccessProvider.overrideWithValue(local),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('local_backup_now')));
    await tester.pumpAndSettle();

    expect(find.text('需要文件权限'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open_storage_settings')));
    await tester.pumpAndSettle();

    expect(local.settingsOpened, isTrue);
    expect(local.savedName, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('从本地选择 zip 后进入恢复确认并提示损坏', (tester) async {
    final local = FakeLocalFileAccess(
      pick: const PickedLocalBackup(name: 'my-backup.zip', bytes: [1, 2, 3, 4]),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: FakeSessionStore(),
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          sessionStoreProvider.overrideWithValue(FakeSessionStore()),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          restoreServiceProvider.overrideWithValue(
            RestoreService(AppDatabase(NativeDatabase.memory())),
          ),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          backupServiceProvider.overrideWithValue(FakeBackupService()),
          localFileAccessProvider.overrideWithValue(local),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('restore_entry')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_local_pick')));
    await tester.pumpAndSettle();

    expect(find.textContaining('my-backup.zip'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm_restore')));
    await tester.pumpAndSettle();

    expect(find.text('备份文件已损坏，无法恢复'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('本地备份管理列出文件并可删除', (tester) async {
    final local = FakeLocalFileAccess(
      items: [
        LocalBackupFile(
          name: 'shootlog-20261213-090000.zip',
          size: 2048,
          modified: DateTime(2026, 12, 13, 9),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: FakeSessionStore(),
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          sessionStoreProvider.overrideWithValue(FakeSessionStore()),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          localFileAccessProvider.overrideWithValue(local),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('local_manage')));
    await tester.pumpAndSettle();

    expect(find.text('本地备份管理'), findsOneWidget);
    expect(find.text('shootlog-20261213-090000.zip'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('local_delete_shootlog-20261213-090000.zip')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_delete_local')));
    await tester.pumpAndSettle();

    expect(local.deleted, ['shootlog-20261213-090000.zip']);
    expect(find.text('还没有本地备份'), findsOneWidget);
    expect(find.text('已删除'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('未授权所有文件访问权限时管理页引导去设置', (tester) async {
    final local = FakeLocalFileAccess(needPermission: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: FakeSessionStore(),
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          sessionStoreProvider.overrideWithValue(FakeSessionStore()),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          webDavConfigStoreProvider.overrideWithValue(FakeWebDavConfigStore()),
          localFileAccessProvider.overrideWithValue(local),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('local_manage')));
    await tester.pumpAndSettle();

    expect(find.textContaining('需要「所有文件访问权限」'), findsOneWidget);
    await tester.tap(find.byKey(const Key('local_open_settings')));
    await tester.pumpAndSettle();

    expect(local.settingsOpened, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('未登录时恢复弹层只提供本地文件并提示登录', (tester) async {
    var webdavCalled = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: FakeSessionStore(),
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          sessionStoreProvider.overrideWithValue(FakeSessionStore()),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          webDavConfigStoreProvider.overrideWithValue(
            FakeWebDavConfigStore()
              ..config = const WebDavConfig(
                baseUrl: WebDavConfig.defaultBaseUrl,
                username: 'k@example.com',
                password: 'app-pass',
              ),
          ),
          webDavApiProvider.overrideWithValue(
            (value) => WebDavApi(
              config: value,
              client: MockClient((_) async {
                webdavCalled = true;
                return http.Response('', 500);
              }),
            ),
          ),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('restore_entry')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore_entry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('restore_local_pick')), findsOneWidget);
    expect(find.text('登录后可恢复服务器备份'), findsOneWidget);
    expect(find.text('登录后可恢复云盘备份'), findsOneWidget);
    expect(webdavCalled, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('关闭云盘备份后隐藏上传入口并保留配置', (tester) async {
    final store = FakeWebDavConfigStore()
      ..config = const WebDavConfig(
        baseUrl: WebDavConfig.defaultBaseUrl,
        username: 'k@example.com',
        password: 'app-pass',
      );
    final session = FakeSessionStore(
      const AuthSession(
        token: 'token-1',
        userId: 'k@example.com',
        identity: 'k@example.com',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupApiProvider.overrideWithValue(
            BackupApi(
              baseUrl: 'https://example.test',
              sessionStore: session,
              client: MockClient((_) async => http.Response('{}', 401)),
            ),
          ),
          sessionStoreProvider.overrideWithValue(session),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          webDavConfigStoreProvider.overrideWithValue(store),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('webdav_backup_now')), findsOneWidget);
    expect(find.byKey(const Key('webdav_manage')), findsOneWidget);

    await tester.tap(find.byKey(const Key('webdav_toggle')));
    await tester.pumpAndSettle();

    expect(store.config!.enabled, isFalse);
    expect(find.textContaining('已关闭'), findsOneWidget);
    expect(find.byKey(const Key('webdav_backup_now')), findsNothing);
    expect(find.byKey(const Key('webdav_manage')), findsNothing);
    expect(find.byKey(const Key('webdav_configure')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
