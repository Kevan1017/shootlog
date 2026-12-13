import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/features/auth/auth_api.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/auth/self_hosted_auth_api.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'k@example.com',
  identity: 'k@example.com',
);

SelfHostedAuthApi apiWith(MockClient client) =>
    SelfHostedAuthApi(baseUrl: 'https://example.test', client: client);

http.Response jsonResponse(Object data, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('登录成功返回 token 和账号', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/login');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['identity'], 'k@example.com');
        return jsonResponse({'token': 'token-1', 'identity': 'k@example.com'}, 200);
      }),
    );

    final session = await api.signIn(
      identity: 'k@example.com',
      password: 'password123',
    );

    expect(session.token, 'token-1');
    expect(session.identity, 'k@example.com');
  });

  test('登录 401 返回账号密码错误', () async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));

    expect(
      () => api.signIn(identity: 'k@example.com', password: 'wrong'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.invalidCredentials,
          'invalidCredentials',
          isTrue,
        ),
      ),
    );
  });

  test('登录 500 返回 HTTP 状态', () async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 500)));

    expect(
      () => api.signIn(identity: 'k@example.com', password: 'password123'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          '登录失败（HTTP 500）',
        ),
      ),
    );
  });

  test('网络异常映射为无法连接服务器', () async {
    final api = apiWith(
      MockClient((_) async => throw http.ClientException('offline')),
    );

    expect(
      () => api.signIn(identity: 'k@example.com', password: 'password123'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          '无法连接服务器，请检查网络',
        ),
      ),
    );
  });

  test('refresh 200 保持登录', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer token-1');
        return http.Response('{"identity":"k@example.com"}', 200);
      }),
    );

    final refreshed = await api.refresh(_session);
    expect(refreshed.token, 'token-1');
  });

  test('refresh 401 判定登录失效', () async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));

    expect(
      () => api.refresh(_session),
      throwsA(
        isA<AuthException>().having(
          (e) => e.invalidCredentials,
          'invalidCredentials',
          isTrue,
        ),
      ),
    );
  });

  test('修改密码成功', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.url.path, '/api/password');
        expect(request.headers['Authorization'], 'Bearer token-1');
        return http.Response('{"ok":true}', 200);
      }),
    );

    await api.changePassword(
      session: _session,
      oldPassword: 'password123',
      newPassword: 'password456',
    );
  });

  test('旧密码错误映射为旧密码不正确', () async {
    final api = apiWith(
      MockClient(
        (_) async => jsonResponse(
          {'code': 'invalid_password', 'message': '旧密码不正确'},
          401,
        ),
      ),
    );

    expect(
      () => api.changePassword(
        session: _session,
        oldPassword: 'wrong',
        newPassword: 'password456',
      ),
      throwsA(
        isA<AuthException>()
            .having((e) => e.message, 'message', '旧密码不正确')
            .having((e) => e.invalidCredentials, 'invalidCredentials', isFalse),
      ),
    );
  });

  test('新密码过短映射为至少 8 位', () async {
    final api = apiWith(
      MockClient(
        (_) async => jsonResponse(
          {'code': 'weak_password', 'message': '新密码至少 8 位'},
          400,
        ),
      ),
    );

    expect(
      () => api.changePassword(
        session: _session,
        oldPassword: 'password123',
        newPassword: 'short',
      ),
      throwsA(
        isA<AuthException>().having((e) => e.message, 'message', '新密码至少 8 位'),
      ),
    );
  });

  test('退出登录调用服务端作废 token', () async {
    var called = false;
    final api = apiWith(
      MockClient((request) async {
        if (request.url.path == '/api/login') {
          return jsonResponse(
            {'token': 'token-1', 'identity': 'k@example.com'},
            200,
          );
        }
        called = true;
        expect(request.method, 'POST');
        expect(request.url.path, '/api/logout');
        expect(request.headers['Authorization'], 'Bearer token-1');
        return http.Response('{"ok":true}', 200);
      }),
    );

    await api.signIn(identity: 'k@example.com', password: 'password123');
    api.signOut();
    await Future<void>.delayed(Duration.zero);

    expect(called, isTrue);
  });
}
