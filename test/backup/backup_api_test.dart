import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/backup/backup_api.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'k@example.com',
  identity: 'k@example.com',
);

BackupApi apiWith(MockClient client, {AuthSession? session}) => BackupApi(
  baseUrl: 'https://example.test',
  sessionStore: FakeSessionStore(session ?? _session),
  client: client,
);

Map<String, dynamic> _itemJson({int id = 1}) => {
  'id': id,
  'filename': 'shootlog-20261212-120000.zip',
  'size': 1024,
  'sha256': 'abcdef0123456789',
  'createdAt': 1765000000,
};

http.Response jsonResponse(Object data, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('列表带 token 并解析记录', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/backups');
        expect(request.headers['Authorization'], 'Bearer token-1');
        return http.Response(
          jsonEncode({
            'items': [_itemJson()],
          }),
          200,
        );
      }),
    );

    final items = await api.list();

    expect(items, hasLength(1));
    expect(items.single.filename, 'shootlog-20261212-120000.zip');
    expect(items.single.size, 1024);
  });

  test('列表 401 判定登录失效', () async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 401)));

    expect(
      () => api.list(),
      throwsA(
        isA<BackupApiException>().having(
          (e) => e.unauthorized,
          'unauthorized',
          isTrue,
        ),
      ),
    );
  });

  test('没有登录状态时不发请求', () async {
    var called = false;
    final api = BackupApi(
      baseUrl: 'https://example.test',
      sessionStore: FakeSessionStore(),
      client: MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      api.list(),
      throwsA(
        isA<BackupApiException>().having(
          (e) => e.unauthorized,
          'unauthorized',
          isTrue,
        ),
      ),
    );
    expect(called, isFalse);
  });

  test('上传成功返回备份记录', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/backups');
        expect(request.headers['Authorization'], 'Bearer token-1');
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        return http.Response(jsonEncode(_itemJson()), 201);
      }),
    );

    final item = await api.upload(
      bytes: [1, 2, 3],
      filename: 'backup.zip',
    );

    expect(item.id, 1);
    expect(item.sha256, 'abcdef0123456789');
  });

  test('上传超限提示文件过大', () async {
    final api = apiWith(MockClient((_) async => http.Response('{}', 413)));

    expect(
      () => api.upload(bytes: [1], filename: 'backup.zip'),
      throwsA(
        isA<BackupApiException>().having(
          (e) => e.message,
          'message',
          '备份文件超过大小限制',
        ),
      ),
    );
  });

  test('下载返回原始字节', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.url.path, '/api/backups/7');
        return http.Response.bytes([9, 8, 7], 200);
      }),
    );

    final bytes = await api.download(7);
    expect(bytes, [9, 8, 7]);
  });

  test('删除成功', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/backups/7');
        return http.Response('{"ok":true}', 200);
      }),
    );

    await api.delete(7);
  });

  test('服务端错误带出 message', () async {
    final api = apiWith(
      MockClient(
        (_) async => jsonResponse(
          {'code': 'internal', 'message': '删除失败，请稍后重试'},
          500,
        ),
      ),
    );

    expect(
      () => api.delete(7),
      throwsA(
        isA<BackupApiException>().having(
          (e) => e.message,
          'message',
          '删除失败，请稍后重试',
        ),
      ),
    );
  });
}
