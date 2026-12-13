import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/features/update/update_service.dart';

MockClient _client(Map<String, dynamic> body, {int status = 200}) {
  return MockClient(
    (_) async => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    ),
  );
}

Map<String, dynamic> _release({
  String tag = 'v1.0.2',
  String body = '修复若干问题',
  String assetName = 'shootlog-1.0.2.apk',
  int size = 66034393,
}) {
  return {
    'tag_name': tag,
    'body': body,
    'assets': [
      {'name': assetName, 'size': size, 'browser_download_url': 'https://example.com/$assetName'},
    ],
  };
}

void main() {
  test('解析最新发行版', () async {
    final api = GitHubUpdateApi(client: _client(_release()));
    final update = await api.fetchLatest();

    expect(update, isNotNull);
    expect(update!.version, '1.0.2');
    expect(update.notes, '修复若干问题');
    expect(update.downloadUrl.toString(), 'https://example.com/shootlog-1.0.2.apk');
    expect(update.sizeBytes, 66034393);
    expect(update.sizeLabel, '63.0 MB');
  });

  test('跳过非 apk 附件', () async {
    final api = GitHubUpdateApi(
      client: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(jsonEncode({
            'tag_name': 'v1.0.3',
            'body': '',
            'assets': [
              {'name': 'notes.txt', 'size': 10, 'browser_download_url': 'https://example.com/a.txt'},
              {'name': 'Shootlog-1.0.3.APK', 'size': 5, 'browser_download_url': 'https://example.com/b.apk'},
            ],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    final update = await api.fetchLatest();

    expect(update!.downloadUrl.toString(), 'https://example.com/b.apk');
  });

  test('非 200 返回 null', () async {
    final api = GitHubUpdateApi(client: _client({'message': 'Not Found'}, status: 404));
    expect(await api.fetchLatest(), isNull);
  });

  test('网络异常返回 null', () async {
    final api = GitHubUpdateApi(
      client: MockClient((_) async => throw http.ClientException('boom')),
    );
    expect(await api.fetchLatest(), isNull);
  });

  test('缺 assets 返回 null', () async {
    final api = GitHubUpdateApi(client: _client({'tag_name': 'v1.0.2'}));
    expect(await api.fetchLatest(), isNull);
  });

  test('版本比较按数字而不是字符串', () {
    expect(isNewerVersion('1.0.10', '1.0.9'), isTrue);
    expect(isNewerVersion('1.1.0', '1.0.9'), isTrue);
    expect(isNewerVersion('v1.0.2', '1.0.1'), isTrue);
    expect(isNewerVersion('1.0.2+5', '1.0.2+4'), isFalse);
    expect(isNewerVersion('1.0.1', '1.0.1'), isFalse);
    expect(isNewerVersion('1.0.0', '1.0.1'), isFalse);
  });
}
