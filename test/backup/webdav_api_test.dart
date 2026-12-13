import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/features/backup/webdav_api.dart';
import 'package:shootlog/features/backup/webdav_config.dart';

const _config = WebDavConfig(
  baseUrl: 'https://dav.example.test/dav/shootlog/',
  username: 'k@example.com',
  password: 'app-pass',
);

WebDavApi apiWith(MockClient client) =>
    WebDavApi(config: _config, client: client);

String _basicAuth() =>
    'Basic ${base64Encode(utf8.encode('k@example.com:app-pass'))}';

String _multistatus() => '''
<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>/dav/shootlog/</D:href>
    <D:propstat><D:prop><D:getcontentlength>0</D:getcontentlength></D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/shootlog/auto-shootlog-20261213-100000.zip</D:href>
    <D:propstat><D:prop>
      <D:getcontentlength>8192</D:getcontentlength>
      <D:getlastmodified>Sun, 13 Dec 2026 10:00:00 GMT</D:getlastmodified>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/shootlog/shootlog-20261212-120000.zip</D:href>
    <D:propstat><D:prop>
      <D:getcontentlength>2048</D:getcontentlength>
      <D:getlastmodified>Sat, 12 Dec 2026 12:00:00 GMT</D:getlastmodified>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/shootlog/shootlog-20261213-090000.zip</D:href>
    <D:propstat><D:prop>
      <D:getcontentlength>4096</D:getcontentlength>
      <D:getlastmodified>Sun, 13 Dec 2026 09:00:00 GMT</D:getlastmodified>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/shootlog/notes.txt</D:href>
    <D:propstat><D:prop><D:getcontentlength>10</D:getcontentlength></D:prop></D:propstat>
  </D:response>
</D:multistatus>
''';

void main() {
  test('上传使用 Basic 认证并写入指定文件名', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.url.path, '/dav/shootlog/backup.zip');
        expect(request.headers['Authorization'], _basicAuth());
        expect(request.headers['content-type'], 'application/zip');
        expect(request.bodyBytes, [1, 2, 3]);
        return http.Response('', 201);
      }),
    );

    await api.upload(bytes: [1, 2, 3], filename: 'backup.zip');
  });

  test('保证目录存在：201 与 405 视为成功，409 提示', () async {
    await apiWith(
      MockClient((request) async {
        expect(request.method, 'MKCOL');
        expect(request.url.path, '/dav/shootlog/');
        return http.Response('', 405);
      }),
    ).ensureFolder();

    await expectLater(
      apiWith(MockClient((_) async => http.Response('', 409))).ensureFolder(),
      throwsA(
        isA<WebDavException>().having(
          (e) => e.message,
          'message',
          contains('创建'),
        ),
      ),
    );
  });

  test('列表解析 PROPFIND 并只保留备份 zip，按时间倒序', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.method, 'PROPFIND');
        expect(request.headers['Depth'], '1');
        expect(request.headers['Authorization'], _basicAuth());
        return http.Response.bytes(
          utf8.encode(_multistatus()),
          207,
          headers: {'content-type': 'application/xml; charset=utf-8'},
        );
      }),
    );

    final items = await api.list();

    expect(items, hasLength(3));
    expect(items.first.name, 'auto-shootlog-20261213-100000.zip');
    expect(items.first.size, 8192);
    expect(items.first.auto, isTrue);
    expect(items[1].name, 'shootlog-20261213-090000.zip');
    expect(items[1].size, 4096);
    expect(items[1].auto, isFalse);
    expect(
      items[1].url,
      'https://dav.example.test/dav/shootlog/shootlog-20261213-090000.zip',
    );
    expect(items[1].modified, DateTime.utc(2026, 12, 13, 9));
    expect(items.last.name, 'shootlog-20261212-120000.zip');
    expect(items.last.auto, isFalse);
  });

  test('目录不存在时列表为空', () async {
    final api = apiWith(MockClient((_) async => http.Response('', 404)));

    expect(await api.list(), isEmpty);
  });

  test('401 判定账号密码错误', () async {
    final api = apiWith(MockClient((_) async => http.Response('', 401)));

    expect(
      () => api.list(),
      throwsA(
        isA<WebDavException>().having(
          (e) => e.authFailed,
          'authFailed',
          isTrue,
        ),
      ),
    );
  });

  test('403 不当作密码错误，提示权限问题', () async {
    final api = apiWith(MockClient((_) async => http.Response('', 403)));

    expect(
      () => api.list(),
      throwsA(
        isA<WebDavException>()
            .having((e) => e.authFailed, 'authFailed', isFalse)
            .having((e) => e.message, 'message', contains('403')),
      ),
    );
  });

  test('下载返回字节，删除 404 视为成功', () async {
    final item = const WebDavItem(
      url: 'https://dav.example.test/dav/shootlog/a.zip',
      name: 'a.zip',
      size: 3,
      modified: null,
    );
    final api = apiWith(
      MockClient((request) async {
        if (request.method == 'GET') {
          expect(request.url.path, '/dav/shootlog/a.zip');
          return http.Response.bytes([7, 8, 9], 200);
        }
        expect(request.method, 'DELETE');
        return http.Response('', 404);
      }),
    );

    expect(await api.download(item), [7, 8, 9]);
    await api.delete(item);
  });

  test('绝对地址指向其它主机时忽略并拒绝访问', () async {
    final api = apiWith(
      MockClient((request) async {
        expect(request.url.host, 'dav.example.test');
        return http.Response.bytes(
          utf8.encode('''
<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>https://evil.example.test/dav/shootlog/shootlog-20261213-090000.zip</D:href>
    <D:propstat><D:prop><D:getcontentlength>10</D:getcontentlength></D:prop></D:propstat>
  </D:response>
</D:multistatus>
'''),
          207,
          headers: {'content-type': 'application/xml; charset=utf-8'},
        );
      }),
    );

    expect(await api.list(), isEmpty);

    const foreign = WebDavItem(
      url: 'https://evil.example.test/dav/shootlog/shootlog-20261213-090000.zip',
      name: 'shootlog-20261213-090000.zip',
      size: 10,
      modified: null,
    );
    expect(
      () => api.download(foreign),
      throwsA(
        isA<WebDavException>().having(
          (e) => e.message,
          'message',
          contains('阻止'),
        ),
      ),
    );
  });
}
