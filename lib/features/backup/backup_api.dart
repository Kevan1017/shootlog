import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/session_store.dart';

class BackupItem {
  const BackupItem({
    required this.id,
    required this.filename,
    required this.size,
    required this.sha256,
    required this.createdAt,
    this.auto = false,
  });

  final int id;
  final String filename;
  final int size;
  final String sha256;
  final DateTime createdAt;
  final bool auto;

  factory BackupItem.fromJson(Map<String, dynamic> json) => BackupItem(
    id: (json['id'] as num).toInt(),
    filename: json['filename'] as String,
    size: (json['size'] as num).toInt(),
    sha256: json['sha256'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (json['createdAt'] as num).toInt() * 1000,
    ),
    auto: json['auto'] as bool? ?? false,
  );
}

class BackupApiException implements Exception {
  const BackupApiException(this.message, {this.unauthorized = false});

  final String message;
  final bool unauthorized;

  @override
  String toString() => message;
}

class BackupApi {
  BackupApi({
    required this.baseUrl,
    required this.sessionStore,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final SessionStore sessionStore;
  final http.Client _client;

  static const _timeout = Duration(seconds: 30);
  static const _transferTimeout = Duration(minutes: 3);

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<List<BackupItem>> list() async {
    final token = await _token();
    final response = await _guard(
      () => _client
          .get(_uri('/api/backups'), headers: _auth(token))
          .timeout(_timeout),
    );
    if (response.statusCode != 200) {
      throw _error(response);
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final items = (data['items'] as List<dynamic>? ?? const [])
        .map((item) => BackupItem.fromJson(item as Map<String, dynamic>))
        .toList();
    return items;
  }

  Future<BackupItem> upload({
    required List<int> bytes,
    required String filename,
  }) async {
    final token = await _token();
    final request = http.MultipartRequest('POST', _uri('/api/backups'))
      ..headers.addAll(_auth(token))
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );

    Future<http.Response> send() async {
      final streamed = await _client.send(request);
      return http.Response.fromStream(streamed);
    }

    final response = await _guard(() => send().timeout(_transferTimeout));
    if (response.statusCode != 201) {
      throw _error(response);
    }
    return BackupItem.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<List<int>> download(int id) async {
    final token = await _token();
    final response = await _guard(
      () => _client
          .get(_uri('/api/backups/$id'), headers: _auth(token))
          .timeout(_transferTimeout),
    );
    if (response.statusCode != 200) {
      throw _error(response);
    }
    return response.bodyBytes;
  }

  Future<void> delete(int id) async {
    final token = await _token();
    final response = await _guard(
      () => _client
          .delete(_uri('/api/backups/$id'), headers: _auth(token))
          .timeout(_timeout),
    );
    if (response.statusCode != 200) {
      throw _error(response);
    }
  }

  Future<String> _token() async {
    final session = await sessionStore.read();
    if (session == null) {
      throw const BackupApiException('登录状态已失效', unauthorized: true);
    }
    return session.token;
  }

  Map<String, String> _auth(String token) => {
    'Authorization': 'Bearer $token',
  };

  Future<http.Response> _guard(
    Future<http.Response> Function() request,
  ) async {
    try {
      return await request();
    } on BackupApiException {
      rethrow;
    } on TimeoutException {
      throw const BackupApiException('连接服务器超时，请检查网络');
    } catch (_) {
      throw const BackupApiException('无法连接服务器，请检查网络');
    }
  }

  BackupApiException _error(http.Response response) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      return const BackupApiException('登录状态已失效', unauthorized: true);
    }
    if (response.statusCode == 413) {
      return const BackupApiException('备份文件超过大小限制');
    }

    String? message;
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map<String, dynamic>) {
        message = data['message'] as String?;
      }
    } catch (_) {}

    return BackupApiException(
      message?.isNotEmpty == true ? message! : '操作失败（HTTP ${response.statusCode}）',
    );
  }
}
