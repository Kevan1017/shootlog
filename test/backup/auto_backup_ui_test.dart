import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/backup/auto_backup_fingerprint.dart';
import 'package:shootlog/features/backup/auto_backup_runner.dart';
import 'package:shootlog/features/backup/auto_backup_settings.dart';
import 'package:shootlog/features/backup/backup_api.dart';
import 'package:shootlog/features/backup/backup_page.dart';
import 'package:shootlog/features/backup/backup_providers.dart';
import 'package:shootlog/features/backup/webdav_config.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'k@example.com',
  identity: 'k@example.com',
);

class FakeAutoBackupSettingsStore implements AutoBackupSettingsStore {
  FakeAutoBackupSettingsStore([this.settings = AutoBackupSettings.empty]);

  AutoBackupSettings settings;

  @override
  Future<AutoBackupSettings> read() async => settings;

  @override
  Future<void> write(AutoBackupSettings value) async => settings = value;
}

class FakeWebDavConfigStore implements WebDavConfigStore {
  FakeWebDavConfigStore([this.config]);

  WebDavConfig? config;

  @override
  Future<WebDavConfig?> read() async => config;

  @override
  Future<void> write(WebDavConfig value) async => config = value;

  @override
  Future<void> clear() async => config = null;
}

Map<String, dynamic> _itemJson(String filename, int createdAt) => {
  'id': 1,
  'filename': filename,
  'size': 1024,
  'sha256': 'sha-1',
  'createdAt': createdAt,
};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late FakeAutoBackupSettingsStore settingsStore;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    settingsStore = FakeAutoBackupSettingsStore();
  });

  tearDown(() => db.close());

  AutoBackupRunner runnerWith({required BackupApi api, DateTime? now}) =>
      AutoBackupRunner(
        settingsStore: settingsStore,
        fingerprint: AutoBackupFingerprint(db),
        api: api,
        createArchive: () async => [1, 2, 3],
        archiveName: ({String prefix = ''}) => '${prefix}shootlog-test.zip',
        now: () => now ?? DateTime(2026, 12, 13, 15),
      );

  BackupApi apiWith(MockClient client, {AuthSession? session}) => BackupApi(
    baseUrl: 'https://example.test',
    sessionStore: FakeSessionStore(session),
    client: client,
  );

  Future<void> pumpPage(
    WidgetTester tester, {
    required BackupApi api,
    AuthSession? session,
    WebDavConfig? webdav,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          backupApiProvider.overrideWithValue(api),
          sessionStoreProvider.overrideWithValue(FakeSessionStore(session)),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          webDavConfigStoreProvider.overrideWithValue(
            FakeWebDavConfigStore(webdav),
          ),
          autoBackupSettingsStoreProvider.overrideWithValue(settingsStore),
          autoBackupRunnerProvider.overrideWithValue(runnerWith(api: api)),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('未登录时只显示本地备份与登录引导', (tester) async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));
    await pumpPage(tester, api: api);

    expect(find.byKey(const Key('local_backup_now')), findsOneWidget);
    expect(find.text('需要登录'), findsOneWidget);
    expect(find.byKey(const Key('backup_now')), findsNothing);
    expect(find.byKey(const Key('server_backup_toggle')), findsNothing);
    expect(find.byKey(const Key('webdav_toggle')), findsNothing);
    expect(find.byKey(const Key('auto_backup_toggle')), findsNothing);

    expect(settingsStore.settings.enabled, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('登录后开启自动备份会立即上传一次并更新状态', (tester) async {
    var uploaded = false;
    final api = apiWith(
      MockClient((request) async {
        if (request.url.path == '/api/backups' && request.method == 'POST') {
          uploaded = true;
          return http.Response(
            jsonEncode(_itemJson('auto-shootlog-test.zip', 1765000000)),
            201,
          );
        }
        if (request.url.path == '/api/backups') {
          return http.Response(jsonEncode({'items': <dynamic>[]}), 200);
        }
        return http.Response('{}', 404);
      }),
      session: _session,
    );
    await pumpPage(tester, api: api, session: _session);

    expect(find.text('开启后数据有变化时自动上传到服务器'), findsOneWidget);

    await tester.tap(find.byKey(const Key('auto_backup_toggle')));
    await tester.pumpAndSettle();

    expect(settingsStore.settings.enabled, isTrue);
    expect(uploaded, isTrue);
    expect(find.textContaining('上次自动备份：2026-12-13 15:00'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('未登录即使配置云盘也不显示云盘与自动备份入口', (tester) async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));
    await pumpPage(
      tester,
      api: api,
      webdav: const WebDavConfig(
        baseUrl: WebDavConfig.defaultBaseUrl,
        username: 'k@example.com',
        password: 'app-pass',
      ),
    );

    expect(find.text('需要登录'), findsOneWidget);
    expect(find.byKey(const Key('webdav_toggle')), findsNothing);
    expect(find.byKey(const Key('webdav_backup_now')), findsNothing);
    expect(find.byKey(const Key('auto_backup_toggle')), findsNothing);
    expect(find.textContaining('k@example.com'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('云盘关闭时自动备份只提示服务器', (tester) async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));
    final webdav = const WebDavConfig(
      baseUrl: WebDavConfig.defaultBaseUrl,
      username: 'k@example.com',
      password: 'app-pass',
    ).withEnabled(false);
    await pumpPage(tester, api: api, session: _session, webdav: webdav);

    expect(find.text('开启后数据有变化时自动上传到服务器'), findsOneWidget);
    expect(find.textContaining('已关闭'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('关闭云端备份后隐藏立即备份并保存开关', (tester) async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));
    await pumpPage(tester, api: api, session: _session);

    expect(find.byKey(const Key('backup_now')), findsOneWidget);

    await tester.tap(find.byKey(const Key('server_backup_toggle')));
    await tester.pumpAndSettle();

    expect(settingsStore.settings.serverEnabled, isFalse);
    expect(find.byKey(const Key('backup_now')), findsNothing);
    expect(find.textContaining('已关闭，开启右侧开关后才会上传'), findsOneWidget);
    expect(find.text('开启云端备份或配置云盘后自动上传'), findsOneWidget);

    await tester.tap(find.byKey(const Key('server_backup_toggle')));
    await tester.pumpAndSettle();

    expect(settingsStore.settings.serverEnabled, isTrue);
    expect(find.byKey(const Key('backup_now')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('状态行显示上次失败原因', (tester) async {
    settingsStore = FakeAutoBackupSettingsStore(
      const AutoBackupSettings(enabled: true, lastFailure: '连接服务器超时，请检查网络'),
    );
    final api = apiWith(
      MockClient((_) async => http.Response(jsonEncode({'items': []}), 200)),
      session: _session,
    );
    await pumpPage(tester, api: api, session: _session);

    expect(find.text('上次自动备份失败：连接服务器超时，请检查网络'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
