import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import 'auth_api.dart';
import 'auth_session.dart';
import 'self_hosted_auth_api.dart';
import 'session_store.dart';

enum ServerStatus { unknown, connected, unreachable }

class AuthState {
  const AuthState({
    required this.authenticated,
    this.identity,
    this.lastIdentity,
    this.serverStatus = ServerStatus.unknown,
    this.latencyMs,
    this.lastVerifiedAt,
  });

  final bool authenticated;
  final String? identity;

  /// 上次成功登录的账号，退出登录后用来预填登录页。
  final String? lastIdentity;
  final ServerStatus serverStatus;

  /// 最近一次校验请求的往返耗时，未连接时为 null。
  final int? latencyMs;

  /// 最近一次校验成功的时间，本机时间，不持久化。
  final DateTime? lastVerifiedAt;

  AuthState copyWith({
    String? identity,
    ServerStatus? serverStatus,
  }) => AuthState(
    authenticated: authenticated,
    identity: identity ?? this.identity,
    lastIdentity: lastIdentity,
    serverStatus: serverStatus ?? this.serverStatus,
    latencyMs: latencyMs,
    lastVerifiedAt: lastVerifiedAt,
  );
}

final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SecureSessionStore(),
);

final authApiProvider = Provider<AuthApi>(
  (ref) => SelfHostedAuthApi(baseUrl: AppConfig.apiBaseUrl),
);

final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends AsyncNotifier<AuthState> {
  SessionStore get _store => ref.read(sessionStoreProvider);
  AuthApi get _api => ref.read(authApiProvider);

  @override
  Future<AuthState> build() async {
    final session = await _store.read();
    final lastIdentity = await _store.readLastIdentity();
    if (session == null) {
      return AuthState(authenticated: false, lastIdentity: lastIdentity);
    }
    unawaited(_verify(session));
    final effectiveIdentity = lastIdentity ?? session.identity;
    if (lastIdentity == null) {
      unawaited(_store.writeLastIdentity(effectiveIdentity));
    }
    return AuthState(
      authenticated: true,
      identity: session.identity,
      lastIdentity: effectiveIdentity,
    );
  }

  Future<void> signIn({
    required String identity,
    required String password,
  }) async {
    final stopwatch = Stopwatch()..start();
    final session = await _api.signIn(identity: identity, password: password);
    stopwatch.stop();
    await _store.write(session);
    await _store.writeLastIdentity(session.identity);
    state = AsyncData(
      AuthState(
        authenticated: true,
        identity: session.identity,
        lastIdentity: session.identity,
        serverStatus: ServerStatus.connected,
        latencyMs: stopwatch.elapsedMilliseconds,
        lastVerifiedAt: DateTime.now(),
      ),
    );
  }

  Future<void> signOut() async {
    final lastIdentity = state.value?.identity ?? await _store.readLastIdentity();
    _api.signOut();
    await _store.clear();
    state = AsyncData(
      AuthState(authenticated: false, lastIdentity: lastIdentity),
    );
  }

  Future<void> _verify(AuthSession session) async {
    final stopwatch = Stopwatch()..start();
    try {
      final refreshed = await _api.refresh(session);
      stopwatch.stop();
      await _store.write(refreshed);
      _updateStatus(
        ServerStatus.connected,
        latencyMs: stopwatch.elapsedMilliseconds,
        verifiedAt: DateTime.now(),
      );
    } catch (_) {
      _updateStatus(ServerStatus.unreachable);
    }
  }

  void _updateStatus(
    ServerStatus status, {
    int? latencyMs,
    DateTime? verifiedAt,
  }) {
    final current = state.value;
    if (current == null || !current.authenticated) return;
    state = AsyncData(
      AuthState(
        authenticated: true,
        identity: current.identity,
        lastIdentity: current.lastIdentity,
        serverStatus: status,
        latencyMs: status == ServerStatus.connected ? latencyMs : null,
        lastVerifiedAt: verifiedAt ?? current.lastVerifiedAt,
      ),
    );
  }
}
