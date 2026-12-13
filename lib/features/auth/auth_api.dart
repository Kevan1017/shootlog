import 'auth_session.dart';

class AuthException implements Exception {
  const AuthException(this.message, {this.invalidCredentials = false});

  final String message;
  final bool invalidCredentials;

  @override
  String toString() => message;
}

abstract class AuthApi {
  Future<AuthSession> signIn({
    required String identity,
    required String password,
  });
  Future<AuthSession> refresh(AuthSession session);
  Future<void> changePassword({
    required AuthSession session,
    required String oldPassword,
    required String newPassword,
  });
  void signOut();
}
