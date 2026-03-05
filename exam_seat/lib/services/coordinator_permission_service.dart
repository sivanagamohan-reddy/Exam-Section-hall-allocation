import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class CoordinatorPermissionException implements Exception {
  const CoordinatorPermissionException(this.message);
  final String message;

  @override
  String toString() => message;
}

class CoordinatorPermissions {
  const CoordinatorPermissions({
    required this.canAccessStudents,
    required this.canAccessSubjects,
    required this.canAccessHalls,
    required this.canAccessSeatAllocations,
    required this.canAccessViewReports,
    required this.canAccessNotifications,
  });

  final bool canAccessStudents;
  final bool canAccessSubjects;
  final bool canAccessHalls;
  final bool canAccessSeatAllocations;
  final bool canAccessViewReports;
  final bool canAccessNotifications;

  factory CoordinatorPermissions.fromJson(Map<String, dynamic> json) {
    return CoordinatorPermissions(
      canAccessStudents: (json['can_access_students'] ?? false) as bool,
      canAccessSubjects: (json['can_access_subjects'] ?? false) as bool,
      canAccessHalls: (json['can_access_halls'] ?? false) as bool,
      canAccessSeatAllocations: (json['can_access_seat_allocations'] ?? false) as bool,
      canAccessViewReports: (json['can_access_view_reports'] ?? false) as bool,
      canAccessNotifications: (json['can_access_notifications'] ?? false) as bool,
    );
  }
}

class CoordinatorPermissionService {
  const CoordinatorPermissionService();

  Future<CoordinatorPermissions> fetch() async {
    final body = await _authorizedJsonRequest(
      method: 'GET',
      endpoint: ApiConfig.coordinatorPermissionsEndpoint,
    );
    return CoordinatorPermissions.fromJson(body);
  }

  Future<CoordinatorPermissions> update({
    bool? canAccessStudents,
    bool? canAccessSubjects,
    bool? canAccessHalls,
    bool? canAccessSeatAllocations,
    bool? canAccessViewReports,
    bool? canAccessNotifications,
  }) async {
    final payload = <String, dynamic>{};
    if (canAccessStudents != null) payload['can_access_students'] = canAccessStudents;
    if (canAccessSubjects != null) payload['can_access_subjects'] = canAccessSubjects;
    if (canAccessHalls != null) payload['can_access_halls'] = canAccessHalls;
    if (canAccessSeatAllocations != null) payload['can_access_seat_allocations'] = canAccessSeatAllocations;
    if (canAccessViewReports != null) payload['can_access_view_reports'] = canAccessViewReports;
    if (canAccessNotifications != null) payload['can_access_notifications'] = canAccessNotifications;

    final body = await _authorizedJsonRequest(
      method: 'PATCH',
      endpoint: ApiConfig.coordinatorPermissionsEndpoint,
      payload: payload,
    );
    return CoordinatorPermissions.fromJson(body);
  }

  Future<Map<String, dynamic>> _authorizedJsonRequest({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const CoordinatorPermissionException('Session expired. Please login again.');
    }

    Future<http.Response> perform(String token) async {
      final uri = Uri.parse('${ApiConfig.baseUrl}$endpoint');
      final headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      switch (method) {
        case 'GET':
          return http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
        case 'PATCH':
          return http.patch(uri, headers: headers, body: jsonEncode(payload ?? const {})).timeout(const Duration(seconds: 20));
        default:
          throw const CoordinatorPermissionException('Unsupported request method.');
      }
    }

    http.Response response = await perform(session.accessToken);
    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const CoordinatorPermissionException('Session expired. Please login again.');
      }
      final next = await TokenStorage.readSession();
      response = await perform(next?.accessToken ?? '');
    }

    Map<String, dynamic> body = <String, dynamic>{};
    final raw = response.body;
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          body = decoded;
        } else {
          body = {'detail': 'Unexpected response from server.'};
        }
      } catch (_) {
        final msg = raw.length > 240 ? '${raw.substring(0, 240)}...' : raw;
        throw CoordinatorPermissionException(
          'Invalid server response. Check backend logs and migrations. Raw: $msg',
        );
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    final detail = (body['detail'] ?? 'Operation failed.').toString();
    throw CoordinatorPermissionException(detail);
  }
}
