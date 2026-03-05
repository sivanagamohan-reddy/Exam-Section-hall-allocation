import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/models/user_session.dart';
import 'package:http/http.dart' as http;

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthService {
  const AuthService();

  Future<UserSession> login({
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.loginEndpoint}');

    final response = await http
        .post(
          uri,
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'username': username.trim(),
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 15));

    final body = _decodeJsonMapOrThrow(
      response.body,
      fallbackMessage: 'Invalid response from backend. Check Django logs and server status.',
    );

    if (response.statusCode != 200) {
      final detail = (body['detail'] ?? 'Login failed.').toString();
      throw AuthException(detail);
    }

    return UserSession.fromJson(body);
  }

  Future<String> getRoleFromToken(String accessToken) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.meEndpoint}');

    final response = await http.get(
      uri,
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $accessToken',
      },
    ).timeout(const Duration(seconds: 15));

    final body = _decodeJsonMapOrThrow(
      response.body,
      fallbackMessage: 'Invalid session response. Please login again.',
    );

    if (response.statusCode != 200) {
      throw const AuthException('Session expired. Please login again.');
    }

    final role = (body['role'] ?? '').toString().trim().toLowerCase();
    if (role.isEmpty) {
      throw const AuthException('Invalid user session.');
    }
    return role;
  }

  Map<String, dynamic> _decodeJsonMapOrThrow(String raw, {required String fallbackMessage}) {
    if (raw.isEmpty) {
      return <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      throw const FormatException('Response is not a JSON object.');
    } catch (_) {
      throw AuthException(fallbackMessage);
    }
  }
}
