class AuthSession {
  const AuthSession({
    required this.token,
    required this.userId,
    required this.identity,
  });

  final String token;
  final String userId;
  final String identity;

  AuthSession copyWith({String? token}) => AuthSession(
    token: token ?? this.token,
    userId: userId,
    identity: identity,
  );

  Map<String, dynamic> toJson() => {
    'token': token,
    'userId': userId,
    'identity': identity,
  };

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    token: json['token'] as String,
    userId: json['userId'] as String,
    identity: json['identity'] as String,
  );
}
