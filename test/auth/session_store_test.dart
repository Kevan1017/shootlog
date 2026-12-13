import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/auth/session_store.dart';

const _key = 'shootlog.auth_session';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('写入后可读回完整会话', () async {
    final store = SecureSessionStore();

    await store.write(
      const AuthSession(token: 't-1', userId: 'u-1', identity: 'k@example.com'),
    );
    final session = await store.read();

    expect(session!.token, 't-1');
    expect(session.userId, 'u-1');
    expect(session.identity, 'k@example.com');
  });

  test('清除后读不到会话', () async {
    final store = SecureSessionStore();
    await store.write(
      const AuthSession(token: 't-1', userId: 'u-1', identity: 'k@example.com'),
    );

    await store.clear();

    expect(await store.read(), isNull);
  });

  test('存储内容损坏时按未登录处理并清除', () async {
    FlutterSecureStorage.setMockInitialValues({_key: 'not-json'});
    final store = SecureSessionStore();

    expect(await store.read(), isNull);
    final raw = await const FlutterSecureStorage().read(key: _key);
    expect(raw, isNull);
  });
}
