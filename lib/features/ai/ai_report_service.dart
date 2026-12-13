import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/format.dart';
import 'ai_config.dart';

class AiException implements Exception {
  const AiException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class AiReportService {
  Future<String> generate({required DateTime date, required String keywords});
}

String buildReportPrompt({
  required DateTime date,
  required String keywords,
  String workProfile = '',
}) {
  final lines = <String>[
    if (workProfile.trim().isNotEmpty) '我的工作：${workProfile.trim()}',
    '日期：${formatDate(date)}',
    '关键词：${keywords.trim()}',
    '',
    '请根据以上关键词写一段当天的工作日志。',
  ];
  return lines.join('\n');
}

const reportSystemPrompt =
    '你是一名工作日志助手，负责把关键词扩写成简洁的中文工作日志。'
    '要求：50–120 字；第一人称；只写关键词包含的事实，不编造人名、数字和结论；'
    '不要寒暄、不要标题、不要列表，直接输出正文。';

class OpenAiReportService implements AiReportService {
  OpenAiReportService({required this.config, this.client});

  final AiConfig config;
  final http.Client? client;

  @override
  Future<String> generate({
    required DateTime date,
    required String keywords,
  }) async {
    final httpClient = client ?? http.Client();
    final base = config.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/chat/completions');

    try {
      final response = await httpClient
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer ${config.apiKey.trim()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': config.model.trim(),
              'temperature': 0.4,
              'max_tokens': 400,
              'messages': [
                {'role': 'system', 'content': reportSystemPrompt},
                {
                  'role': 'user',
                  'content': buildReportPrompt(
                    date: date,
                    keywords: keywords,
                    workProfile: config.workProfile,
                  ),
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AiException('API Key 无效，请到账户 → AI 设置检查');
      }
      if (response.statusCode == 429) {
        throw const AiException('调用过于频繁，请稍后再试');
      }
      if (response.statusCode != 200) {
        throw AiException('生成失败（HTTP ${response.statusCode}）');
      }

      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final choices = data['choices'] as List<dynamic>?;
      final message = choices == null || choices.isEmpty
          ? null
          : (choices.first as Map<String, dynamic>)['message']
                    as Map<String, dynamic>?;
      final content = (message?['content'] as String?)?.trim();
      if (content == null || content.isEmpty) {
        throw const AiException('模型没有返回内容，请重试');
      }
      return content;
    } on AiException {
      rethrow;
    } on SocketException {
      throw const AiException('无法连接 AI 服务，请检查网络');
    } on http.ClientException {
      throw const AiException('无法连接 AI 服务，请检查网络');
    } on TimeoutException {
      throw const AiException('生成超时，请重试');
    } finally {
      if (client == null) httpClient.close();
    }
  }
}
