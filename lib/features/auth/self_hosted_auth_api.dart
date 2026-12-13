import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_api.dart';
import 'auth_session.dart';

/// 自建 shootlog 服务的认证客户端：邮箱密码换不透明 token，服务端只做校验。
class SelfHostedAuthApi implements AuthApi {
  SelfHostedAuthApi({required this.baseUrl, http.Client? client})
    : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  static const _timeout = Duration(seconds: 20);

  String? _token;

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Map<String, String> _headers({bool json = false, String? token}) => {
    if (json) 'Content-Type': 'application/json; charset=utf-8',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  @override
  Future<AuthSession> signIn({
    required String identity,
    required String password,
  }) async {
    try {
      final response = await _client
          .post(
            _uri('/api/login'),
            headers: _headers(json: true),
            body: jsonEncode({'identity': identity, 'password': password}),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final data =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final token = data['token'] as String;
        _token = token;
        return AuthSession(
          token: token,
          userId: identity,
          identity: (data['identity'] as String?) ?? identity,
        );
      }
      if (response.statusCode == 400 || response.statusCode == 401) {
        throw const AuthException('账号或密码不正确', invalidCredentials: true);
      }
      throw AuthException('登录失败（HTTP ${response.statusCode}）');
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException('无法连接服务器，请检查网络');
    }
  }

  @override
  Future<AuthSession> refresh(AuthSession session) async {
    _token = session.token;
    try {
      final response = await _client
          .get(
            _uri('/api/me'),
            headers: _headers(token: session.token),
          )
          .timeout(_timeout);
      if (response.statusCode == 200) {
        return session;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AuthException('登录状态已失效', invalidCredentials: true);
      }
      throw AuthException('服务器响应异常（HTTP ${response.statusCode}）');
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException('无法连接服务器，请检查网络');
    }
  }

  @override
  Future<void> changePassword({
    required AuthSession session,
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      final response = await _client
          .post(
            _uri('/api/password'),
            headers: _headers(json: true, token: session.token),
            body: jsonEncode({
              'oldPassword': oldPassword,
              'newPassword': newPassword,
            }),
          )
          .timeout(_timeout);
      if (response.statusCode == 200) {
        return;
      }

      final code = _errorCode(response.bodyBytes);
      if (response.statusCode == 401) {
        throw AuthException(
          code == 'invalid_password' ? '旧密码不正确' : '登录状态已失效',
          invalidCredentials: code != 'invalid_password',
        );
      }
      if (response.statusCode == 400) {
        throw const AuthException('新密码至少 8 位');
      }
      throw AuthException('修改密码失败（HTTP ${response.statusCode}）');
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException('无法连接服务器，请检查网络');
    }
  }

  @override
  void signOut() {
    final token = _token;
    _token = null;
    if (token == null) return;

    // 退出不阻塞界面，失败也只影响服务端 token 是否立刻作废。
    unawaited(() async {
      try {
        await _client
            .post(_uri('/api/logout'), headers: _headers(token: token))
            .timeout(_timeout);
      } catch (_) {}
    }());
  }

  String? _errorCode(List<int> body) {
    try {
      final data = jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
      return data['code'] as String?;
    } catch (_) {
      return null;
    }
  }
}
