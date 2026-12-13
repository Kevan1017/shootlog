import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shootlog/features/ai/ai_config.dart';
import 'package:shootlog/features/ai/ai_report_service.dart';

const _config = AiConfig(
  baseUrl: 'https://api.example.com/v1/',
  model: 'test-model',
  apiKey: 'test-key',
);

void main() {
  test('请求带上鉴权、模型和关键词，并解析返回内容', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '  今天完成了外景补拍。  '},
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = OpenAiReportService(config: _config, client: client);
    final text = await service.generate(
      date: DateTime(2026, 10, 31),
      keywords: '外景、补拍两个镜头',
    );

    expect(text, '今天完成了外景补拍。');
    expect(captured.url.toString(), 'https://api.example.com/v1/chat/completions');
    expect(captured.headers['Authorization'], 'Bearer test-key');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['model'], 'test-model');
    final messages = body['messages'] as List<dynamic>;
    final user = messages.last as Map<String, dynamic>;
    expect(user['content'], contains('2026-10-31'));
    expect(user['content'], contains('外景、补拍两个镜头'));
  });

  test('401 时给出 Key 无效提示', () async {
    final client = MockClient((_) async => http.Response('{"code":401}', 401));
    final service = OpenAiReportService(config: _config, client: client);

    await expectLater(
      service.generate(date: DateTime(2026, 10, 31), keywords: '外景'),
      throwsA(
        isA<AiException>().having(
          (e) => e.message,
          'message',
          contains('API Key'),
        ),
      ),
    );
  });

  test('配置工作描述后提示词带上它', () {
    final prompt = buildReportPrompt(
      date: DateTime(2026, 10, 31),
      keywords: '外景',
      workProfile: '影视摄影、广告拍摄',
    );

    expect(prompt, contains('我的工作：影视摄影、广告拍摄'));
  });

  test('返回内容为空时抛错', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '   '},
            },
          ],
        }),
        200,
      ),
    );
    final service = OpenAiReportService(config: _config, client: client);

    await expectLater(
      service.generate(date: DateTime(2026, 10, 31), keywords: '外景'),
      throwsA(isA<AiException>()),
    );
  });
}
