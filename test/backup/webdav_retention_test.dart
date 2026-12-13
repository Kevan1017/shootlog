import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/features/backup/backup_retention.dart';
import 'package:shootlog/features/backup/webdav_api.dart';
import 'package:shootlog/features/backup/webdav_config.dart';

const _config = WebDavConfig(
  baseUrl: WebDavConfig.defaultBaseUrl,
  username: 'k@example.com',
  password: 'app-pass',
);

String _multistatus(int count) {
  final base = _config.backupFolderUrl;
  final responses = [
    '<d:response><d:href>$base</d:href></d:response>',
    for (var i = 1; i <= count; i++)
      '<d:response><d:href>${base}shootlog-2026120$i-090000.zip</d:href>'
          '<d:propstat><d:prop>'
          '<d:getcontentlength>1024</d:getcontentlength>'
          '<d:getlastmodified>${HttpDate.format(DateTime.utc(2026, 12, i, 9))}'
          '</d:getlastmodified>'
          '</d:prop></d:propstat></d:response>',
  ];
  return '<?xml version="1.0" encoding="utf-8"?>'
      '<d:multistatus xmlns:d="DAV:">${responses.join()}</d:multistatus>';
}

MockClient _client({
  required int count,
  required List<String> deleted,
  int deleteStatus = 200,
}) => MockClient((request) async {
  if (request.method == 'PROPFIND') {
    return http.Response(_multistatus(count), 207);
  }
  expect(request.method, 'DELETE');
  deleted.add(request.url.toString());
  return http.Response('', deleteStatus);
});

void main() {
  test('云盘备份只保留最近 5 份', () async {
    final deleted = <String>[];
    final api = WebDavApi(
      config: _config,
      client: _client(count: 7, deleted: deleted),
    );

    await pruneWebDavBackups(api);

    expect(deleted, [
      'https://dav.jianguoyun.com/dav/shootlog/shootlog-20261202-090000.zip',
      'https://dav.jianguoyun.com/dav/shootlog/shootlog-20261201-090000.zip',
    ]);
  });

  test('删除失败不影响其他清理', () async {
    final deleted = <String>[];
    final api = WebDavApi(
      config: _config,
      client: _client(count: 6, deleted: deleted, deleteStatus: 500),
    );

    await pruneWebDavBackups(api);

    expect(deleted, hasLength(1));
  });
}
