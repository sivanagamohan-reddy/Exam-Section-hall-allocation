class UserSession {
  const UserSession({
    required this.username,
    required this.fullName,
    required this.role,
    required this.accessToken,
    required this.refreshToken,
  });

  final String username;
  final String fullName;
  final String role;
  final String accessToken;
  final String refreshToken;

  factory UserSession.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>;
    return UserSession(
      username: (user['username'] ?? '') as String,
      fullName: (user['full_name'] ?? user['username'] ?? '') as String,
      role: (user['role'] ?? '') as String,
      accessToken: (json['access'] ?? '') as String,
      refreshToken: (json['refresh'] ?? '') as String,
    );
  }
}
