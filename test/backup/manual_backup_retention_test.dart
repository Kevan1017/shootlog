import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/backup/backup_api.dart';
import 'package:shootlog/features/backup/backup_retention.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'k@example.com',
  identity: 'k@example.com',
);

Map<String, dynamic> _itemJson({
  required int id,
  required String filename,
  required int createdAt,
  bool auto = false,
}) => {
  'id': id,
  'filename': filename,
  'size': 1024,
  'sha256': 'sha-$id',
  'createdAt': createdAt,
  'auto': auto,
};

BackupApi _apiWith(MockClient client) => BackupApi(
  baseUrl: 'https://example.test',
  sessionStore: FakeSessionStore(_session),
  client: client,
);

MockClient _client({
  required List<Map<String, dynamic>> items,
  required List<int> deleted,
  int deleteStatus = 200,
}) => MockClient((request) async {
  if (request.method == 'GET') {
    return http.Response(jsonEncode({'items': items}), 200);
  }
  expect(request.method, 'DELETE');
  deleted.add(int.parse(request.url.pathSegments.last));
  return http.Response('{"ok":true}', deleteStatus);
});

void main() {
  test('手动备份只保留最近 5 份', () async {
    final deleted = <int>[];
    final api = _apiWith(
      _client(
        deleted: deleted,
        items: [
          for (var i = 1; i <= 7; i++)
            _itemJson(
              id: i,
              filename: 'shootlog-2026120$i-090000.zip',
              createdAt: 100 * i,
            ),
        ],
      ),
    );

    await pruneManualBackups(api);

    expect(deleted.toSet(), {1, 2});
  });

  test('自动备份不占手动备份名额', () async {
    final deleted = <int>[];
    final api = _apiWith(
      _client(
        deleted: deleted,
        items: [
          for (var i = 1; i <= 5; i++)
            _itemJson(
              id: i,
              filename: 'shootlog-2026120$i-090000.zip',
              createdAt: 100 * i,
            ),
          for (var i = 6; i <= 8; i++)
            _itemJson(
              id: i,
              filename: 'auto-shootlog-2026120$i-090000.zip',
              createdAt: 100 * i,
              auto: true,
            ),
          // 旧服务端改名后没有标记，按文件名前缀识别。
          _itemJson(
            id: 20,
            filename: 'auto-shootlog-20261209-090000.zip',
            createdAt: 2000,
          ),
        ],
      ),
    );

    await pruneManualBackups(api);

    expect(deleted, isEmpty);
  });

  test('单份删除失败不影响其他清理', () async {
    final deleted = <int>[];
    final api = _apiWith(
      _client(
        deleted: deleted,
        deleteStatus: 500,
        items: [
          for (var i = 1; i <= 6; i++)
            _itemJson(
              id: i,
              filename: 'shootlog-2026120$i-090000.zip',
              createdAt: 100 * i,
            ),
        ],
      ),
    );

    await pruneManualBackups(api);

    expect(deleted, [1]);
  });
}
