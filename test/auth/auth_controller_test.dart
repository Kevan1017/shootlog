import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/auth/auth_api.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/auth/session_store.dart';

import '../helpers/auth_fakes.dart';

ProviderContainer createContainer({
  required SessionStore store,
  required AuthApi api,
}) {
  final container = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      authApiProvider.overrideWithValue(api),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

void main() {
  test('本地无 token 时进入未登录状态', () async {
    final container = createContainer(
      store: FakeSessionStore(),
      api: FakeAuthApi(),
    );

    final state = await container.read(authControllerProvider.future);

    expect(state.authenticated, isFalse);
    expect(state.identity, isNull);
  });

  test('有 token 时不等待网络即可判定已登录', () async {
    final blocker = Completer<AuthSession>();
    final container = createContainer(
      store: FakeSessionStore(_session),
      api: FakeAuthApi(refreshCompleter: blocker),
    );

    final state = await container
        .read(authControllerProvider.future)
        .timeout(const Duration(seconds: 1));

    expect(state.authenticated, isTrue);
    expect(state.identity, 'k@example.com');
    expect(state.serverStatus, ServerStatus.unknown);
  });

  test('后台刷新成功：标记已连接并更新 token', () async {
    final store = FakeSessionStore(_session);
    final container = createContainer(store: store, api: FakeAuthApi());

    await container.read(authControllerProvider.future);
    await pumpEventQueue();

    final state = container.read(authControllerProvider).value!;
    expect(state.authenticated, isTrue);
    expect(state.serverStatus, ServerStatus.connected);
    expect(store.session!.token, 'token-2');
  });

  test('后台刷新失败：仍保持登录，只标记未连接', () async {
    final store = FakeSessionStore(_session);
    final container = createContainer(
      store: store,
      api: FakeAuthApi(refreshError: Exception('offline')),
    );

    await container.read(authControllerProvider.future);
    await pumpEventQueue();

    final state = container.read(authControllerProvider).value!;
    expect(state.authenticated, isTrue);
    expect(state.serverStatus, ServerStatus.unreachable);
    expect(store.session!.token, 'token-1');
  });

  test('登录成功后写入 token', () async {
    final store = FakeSessionStore();
    final container = createContainer(store: store, api: FakeAuthApi());
    await container.read(authControllerProvider.future);

    await container
        .read(authControllerProvider.notifier)
        .signIn(identity: 'k@example.com', password: 'secret');

    expect(store.writeCount, 1);
    expect(store.session!.token, 'token-1');
    expect(store.session!.identity, 'k@example.com');
    expect(store.lastIdentity, 'k@example.com');
    expect(container.read(authControllerProvider).value!.authenticated, isTrue);
  });

  test('无 token 时保留上次登录账号', () async {
    final container = createContainer(
      store: FakeSessionStore(null, 'k@example.com'),
      api: FakeAuthApi(),
    );

    final state = await container.read(authControllerProvider.future);

    expect(state.authenticated, isFalse);
    expect(state.lastIdentity, 'k@example.com');
  });

  test('登录失败不写入 token', () async {
    final store = FakeSessionStore();
    final container = createContainer(
      store: store,
      api: FakeAuthApi(
        signInError: const AuthException(
          '账号或密码不正确',
          invalidCredentials: true,
        ),
      ),
    );
    await container.read(authControllerProvider.future);

    await expectLater(
      container
          .read(authControllerProvider.notifier)
          .signIn(identity: 'k@example.com', password: 'wrong'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.invalidCredentials,
          'invalidCredentials',
          isTrue,
        ),
      ),
    );

    expect(store.writeCount, 0);
    expect(store.session, isNull);
    expect(
      container.read(authControllerProvider).value!.authenticated,
      isFalse,
    );
  });

  test('退出登录清空 token 并回到未登录', () async {
    final store = FakeSessionStore(_session);
    final api = FakeAuthApi();
    final container = createContainer(store: store, api: api);
    await container.read(authControllerProvider.future);

    await container.read(authControllerProvider.notifier).signOut();

    expect(store.session, isNull);
    expect(store.lastIdentity, 'k@example.com');
    expect(api.signOutCount, 1);
    final state = container.read(authControllerProvider).value!;
    expect(state.authenticated, isFalse);
    expect(state.lastIdentity, 'k@example.com');
  });
}
