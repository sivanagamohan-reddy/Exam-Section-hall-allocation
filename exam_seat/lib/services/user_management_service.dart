import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class UserManagementException implements Exception {
  const UserManagementException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ManagedUser {
  const ManagedUser({
    required this.id,
    required this.username,
    required this.role,
    required this.isActive,
  });

  final int id;
  final String username;
  final String role;
  final bool isActive;

  factory ManagedUser.fromJson(Map<String, dynamic> json) {
    return ManagedUser(
      id: json['id'] as int,
      username: (json['username'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      isActive: (json['is_active'] ?? true) as bool,
    );
  }
}

class UserManagementService {
  const UserManagementService();

  Future<ManagedUser> createUser({
    required String username,
    required String password,
    required String role,
  }) async {
    final body = await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.usersCreateEndpoint,
      payload: {
        'username': username.trim(),
        'password': password,
        'role': role,
      },
    );
    return ManagedUser.fromJson(body['user'] as Map<String, dynamic>);
  }

  Future<ManagedUser> searchUser(String query) async {
    final qs = Uri(queryParameters: {'query': query.trim()}).query;
    final body = await _authorizedJsonRequest(
      method: 'GET',
      endpoint: '${ApiConfig.usersSearchEndpoint}?$qs',
    );
    return ManagedUser.fromJson(body['user'] as Map<String, dynamic>);
  }

  Future<ManagedUser> updateUser({
    required int userId,
    String? password,
    String? role,
  }) async {
    final payload = <String, dynamic>{};
    if ((password ?? '').isNotEmpty) {
      payload['password'] = password;
    }
    if ((role ?? '').isNotEmpty) {
      payload['role'] = role;
    }
    final body = await _authorizedJsonRequest(
      method: 'PATCH',
      endpoint: ApiConfig.userUpdateEndpoint(userId),
      payload: payload,
    );
    return ManagedUser.fromJson(body['user'] as Map<String, dynamic>);
  }

  Future<void> removeUser({
    required int userId,
    required String confirmUsername,
  }) async {
    await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.userRemoveEndpoint(userId),
      payload: {
        'confirm_username': confirmUsername.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> _authorizedJsonRequest({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const UserManagementException('Session expired. Please login again.');
    }

    Future<http.Response> perform(String token) async {
      final uri = Uri.parse('${ApiConfig.baseUrl}$endpoint');
      final headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      switch (method) {
        case 'POST':
          return http.post(uri, headers: headers, body: jsonEncode(payload ?? const {})).timeout(const Duration(seconds: 20));
        case 'PATCH':
          return http.patch(uri, headers: headers, body: jsonEncode(payload ?? const {})).timeout(const Duration(seconds: 20));
        case 'GET':
          return http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
        default:
          throw const UserManagementException('Unsupported request method.');
      }
    }

    http.Response response = await perform(session.accessToken);
    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const UserManagementException('Session expired. Please login again.');
      }
      final newSession = await TokenStorage.readSession();
      response = await perform(newSession?.accessToken ?? '');
    }

    final body = response.body.isNotEmpty
        ? (jsonDecode(response.body) as Map<String, dynamic>)
        : <String, dynamic>{};

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    final detail = (body['detail'] ?? 'Operation failed.').toString();
    throw UserManagementException(detail);
  }
}
