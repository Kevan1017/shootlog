import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/account/account_page.dart';
import 'package:shootlog/features/ai/ai_settings_page.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/backup/auto_backup_settings.dart';
import 'package:shootlog/features/backup/backup_providers.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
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

Future<void> _pumpAccount(
  WidgetTester tester,
  AutoBackupSettings settings, {
  AuthSession? session,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(FakeSessionStore(session)),
        authApiProvider.overrideWithValue(FakeAuthApi()),
        autoBackupSettingsStoreProvider.overrideWithValue(
          FakeAutoBackupSettingsStore(settings),
        ),
      ],
      child: const MaterialApp(home: AccountPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('自动备份失败时在备份行显示提醒点', (tester) async {
    await _pumpAccount(
      tester,
      const AutoBackupSettings(enabled: true, lastFailure: '连接服务器超时，请检查网络'),
    );

    expect(find.byKey(const Key('backup_warning_dot')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('自动备份正常或关闭时不显示提醒点', (tester) async {
    await _pumpAccount(
      tester,
      const AutoBackupSettings(enabled: true),
    );

    expect(find.byKey(const Key('backup_warning_dot')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('未登录时显示登录按钮且 AI 设置不可用', (tester) async {
    await _pumpAccount(tester, AutoBackupSettings.empty);

    expect(find.text('未登录'), findsOneWidget);
    expect(find.byKey(const Key('login_entry')), findsOneWidget);
    expect(find.text('登录后可用'), findsOneWidget);
    expect(find.byKey(const Key('change_password')), findsNothing);
    expect(find.byKey(const Key('sign_out')), findsNothing);

    await tester.tap(find.byKey(const Key('ai_settings')));
    await tester.pumpAndSettle();
    expect(find.byType(AiSettingsPage), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('登录后显示账号信息与修改密码', (tester) async {
    await _pumpAccount(
      tester,
      AutoBackupSettings.empty,
      session: _session,
    );

    expect(find.text('k@example.com'), findsOneWidget);
    expect(find.byKey(const Key('login_entry')), findsNothing);
    expect(find.byKey(const Key('change_password')), findsOneWidget);
    expect(find.byKey(const Key('sign_out')), findsOneWidget);
    expect(find.text('登录后可用'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
