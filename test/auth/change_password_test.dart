import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/auth/auth_api.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/auth/change_password_page.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

void main() {
  testWidgets('修改密码成功：显示成功提示并返回上一页', (tester) async {
    final store = FakeSessionStore(_session);
    final api = FakeAuthApi();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          authApiProvider.overrideWithValue(api),
          authControllerProvider.overrideWith(
            () => AuthController(),
          ),
        ],
        child: const MaterialApp(
          home: ChangePasswordPage(),
        ),
      ),
    );

    await tester.enterText(find.byKey(const Key('old_password')), 'old123');
    await tester.enterText(find.byKey(const Key('new_password')), 'new12345');
    await tester.enterText(
      find.byKey(const Key('confirm_password')),
      'new12345',
    );

    await tester.tap(find.byKey(const Key('change_password_submit')));
    await tester.pump();
    
    // Check that SnackBar is shown
    expect(find.text('密码已修改'), findsOneWidget);
    
    await tester.pumpAndSettle();

    expect(api.changePasswordCount, 1);
    expect(find.byType(ChangePasswordPage), findsNothing);
  });

  testWidgets('旧密码为空时显示验证错误', (tester) async {
    final store = FakeSessionStore(_session);
    final api = FakeAuthApi();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          authApiProvider.overrideWithValue(api),
          authControllerProvider.overrideWith(
            () => AuthController(),
          ),
        ],
        child: const MaterialApp(
          home: ChangePasswordPage(),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('change_password_submit')));
    await tester.pumpAndSettle();

    expect(find.text('请输入旧密码'), findsOneWidget);
    expect(api.changePasswordCount, 0);
  });

  testWidgets('新密码少于 8 位时显示验证错误', (tester) async {
    final store = FakeSessionStore(_session);
    final api = FakeAuthApi();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          authApiProvider.overrideWithValue(api),
          authControllerProvider.overrideWith(
            () => AuthController(),
          ),
        ],
        child: const MaterialApp(
          home: ChangePasswordPage(),
        ),
      ),
    );

    await tester.enterText(find.byKey(const Key('old_password')), 'old123');
    await tester.enterText(find.byKey(const Key('new_password')), 'short');
    await tester.enterText(find.byKey(const Key('confirm_password')), 'short');

    await tester.tap(find.byKey(const Key('change_password_submit')));
    await tester.pumpAndSettle();

    expect(find.text('密码至少 8 位'), findsOneWidget);
    expect(api.changePasswordCount, 0);
  });

  testWidgets('两次密码不一致时显示验证错误', (tester) async {
    final store = FakeSessionStore(_session);
    final api = FakeAuthApi();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          authApiProvider.overrideWithValue(api),
          authControllerProvider.overrideWith(
            () => AuthController(),
          ),
        ],
        child: const MaterialApp(
          home: ChangePasswordPage(),
        ),
      ),
    );

    await tester.enterText(find.byKey(const Key('old_password')), 'old123');
    await tester.enterText(find.byKey(const Key('new_password')), 'new12345');
    await tester.enterText(
      find.byKey(const Key('confirm_password')),
      'different',
    );

    await tester.tap(find.byKey(const Key('change_password_submit')));
    await tester.pumpAndSettle();

    expect(find.text('两次输入的密码不一致'), findsOneWidget);
    expect(api.changePasswordCount, 0);
  });

  testWidgets('API 返回错误时显示错误信息', (tester) async {
    final store = FakeSessionStore(_session);
    final api = FakeAuthApi(
      changePasswordError: const AuthException('旧密码不正确'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          authApiProvider.overrideWithValue(api),
          authControllerProvider.overrideWith(
            () => AuthController(),
          ),
        ],
        child: const MaterialApp(
          home: ChangePasswordPage(),
        ),
      ),
    );

    await tester.enterText(find.byKey(const Key('old_password')), 'wrong');
    await tester.enterText(find.byKey(const Key('new_password')), 'new12345');
    await tester.enterText(
      find.byKey(const Key('confirm_password')),
      'new12345',
    );

    await tester.tap(find.byKey(const Key('change_password_submit')));
    await tester.pumpAndSettle();

    expect(find.text('旧密码不正确'), findsOneWidget);
    expect(api.changePasswordCount, 1);
  });
}
