import 'dart:async';

import 'package:shootlog/features/auth/auth_api.dart';
import 'package:shootlog/features/auth/auth_session.dart';
import 'package:shootlog/features/auth/session_store.dart';

class FakeSessionStore implements SessionStore {
  FakeSessionStore([this.session, this.lastIdentity]);

  AuthSession? session;
  String? lastIdentity;
  int writeCount = 0;

  @override
  Future<AuthSession?> read() async => session;

  @override
  Future<void> write(AuthSession value) async {
    session = value;
    writeCount += 1;
  }

  @override
  Future<void> clear() async {
    session = null;
  }

  @override
  Future<String?> readLastIdentity() async => lastIdentity;

  @override
  Future<void> writeLastIdentity(String identity) async {
    lastIdentity = identity;
  }
}

class FakeAuthApi implements AuthApi {
  FakeAuthApi({
    this.signInError,
    this.refreshError,
    this.refreshCompleter,
    this.changePasswordError,
  });

  Object? signInError;
  Object? refreshError;
  Completer<AuthSession>? refreshCompleter;
  Object? changePasswordError;
  int signOutCount = 0;
  int changePasswordCount = 0;

  @override
  Future<AuthSession> signIn({
    required String identity,
    required String password,
  }) async {
    if (signInError != null) throw signInError!;
    return AuthSession(token: 'token-1', userId: 'user-1', identity: identity);
  }

  @override
  Future<AuthSession> refresh(AuthSession session) {
    final completer = refreshCompleter;
    if (completer != null) return completer.future;
    if (refreshError != null) return Future.error(refreshError!);
    return Future.value(session.copyWith(token: 'token-2'));
  }

  @override
  Future<void> changePassword({
    required AuthSession session,
    required String oldPassword,
    required String newPassword,
  }) async {
    changePasswordCount += 1;
    if (changePasswordError != null) throw changePasswordError!;
  }

  @override
  void signOut() => signOutCount += 1;
}
