import 'dart:async';
import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class FacultyServiceException implements Exception {
  const FacultyServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FacultyBlock {
  const FacultyBlock({required this.id, required this.name});
  final int id;
  final String name;

  factory FacultyBlock.fromJson(Map<String, dynamic> json) =>
      FacultyBlock(id: (json['id'] ?? 0) as int, name: (json['name'] ?? '').toString());
}

class FacultyFloor {
  const FacultyFloor({required this.id, required this.name, required this.blockId});
  final int id;
  final String name;
  final int blockId;

  factory FacultyFloor.fromJson(Map<String, dynamic> json) => FacultyFloor(
        id: (json['id'] ?? 0) as int,
        name: (json['name'] ?? '').toString(),
        blockId: (json['block_id'] ?? 0) as int,
      );
}

class FacultyHall {
  const FacultyHall({required this.id, required this.name, required this.floorId, required this.blockId});
  final int id;
  final String name;
  final int floorId;
  final int blockId;

  factory FacultyHall.fromJson(Map<String, dynamic> json) => FacultyHall(
        id: (json['id'] ?? 0) as int,
        name: (json['name'] ?? '').toString(),
        floorId: (json['floor_id'] ?? 0) as int,
        blockId: (json['block_id'] ?? 0) as int,
      );
}

class FacultyAssignment {
  const FacultyAssignment({
    required this.username,
    required this.role,
    required this.blockName,
    required this.floorName,
    required this.hallName,
  });

  final String username;
  final String role;
  final String blockName;
  final String floorName;
  final String hallName;

  factory FacultyAssignment.fromJson(Map<String, dynamic> json) => FacultyAssignment(
        username: (json['username'] ?? '').toString(),
        role: (json['role'] ?? '').toString(),
        blockName: (json['block_name'] ?? '').toString(),
        floorName: (json['floor_name'] ?? '').toString(),
        hallName: (json['hall_name'] ?? '').toString(),
      );
}

class FacultyMetaData {
  const FacultyMetaData({
    required this.blocks,
    required this.floors,
    required this.halls,
    required this.assignments,
  });

  final List<FacultyBlock> blocks;
  final List<FacultyFloor> floors;
  final List<FacultyHall> halls;
  final List<FacultyAssignment> assignments;

  factory FacultyMetaData.fromJson(Map<String, dynamic> json) => FacultyMetaData(
        blocks: (json['blocks'] as List<dynamic>? ?? const [])
            .map((e) => FacultyBlock.fromJson(e as Map<String, dynamic>))
            .toList(),
        floors: (json['floors'] as List<dynamic>? ?? const [])
            .map((e) => FacultyFloor.fromJson(e as Map<String, dynamic>))
            .toList(),
        halls: (json['halls'] as List<dynamic>? ?? const [])
            .map((e) => FacultyHall.fromJson(e as Map<String, dynamic>))
            .toList(),
        assignments: (json['assignments'] as List<dynamic>? ?? const [])
            .map((e) => FacultyAssignment.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class FacultyService {
  const FacultyService();

  Future<FacultyMetaData> fetchMeta() async {
    final body = await _authorizedJsonRequest(method: 'GET', endpoint: ApiConfig.facultyMetaEndpoint);
    return FacultyMetaData.fromJson(body);
  }

  Future<FacultyAssignment> assignFaculty({
    required String username,
    required int blockId,
    required int floorId,
    required int hallId,
  }) async {
    final body = await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.facultyAssignEndpoint,
      payload: {
        'username': username.trim(),
        'block_id': blockId,
        'floor_id': floorId,
        'hall_id': hallId,
      },
    );
    final assignment = (body['assignment'] as Map<String, dynamic>? ?? const {});
    return FacultyAssignment.fromJson(assignment);
  }

  Future<void> unassignFaculty({
    required String username,
  }) async {
    await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.facultyUnassignEndpoint,
      payload: {'username': username.trim()},
    );
  }

  Future<Map<String, dynamic>> _authorizedJsonRequest({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const FacultyServiceException('Session expired. Please login again.');
    }
    final uri = Uri.parse('${ApiConfig.baseUrl}$endpoint');

    Future<http.Response> perform(String token) {
      final headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      if (method == 'GET') {
        return http.get(uri, headers: headers).timeout(const Duration(seconds: 30));
      }
      if (method == 'POST') {
        return http.post(uri, headers: headers, body: jsonEncode(payload ?? const {})).timeout(const Duration(seconds: 30));
      }
      throw const FacultyServiceException('Unsupported request method.');
    }

    http.Response response;
    try {
      response = await perform(session.accessToken);
    } on TimeoutException {
      throw const FacultyServiceException('Request timed out.');
    } on http.ClientException {
      throw const FacultyServiceException('Backend not reachable. Start Django server on port 8000.');
    }

    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const FacultyServiceException('Session expired. Please login again.');
      }
      final next = await TokenStorage.readSession();
      response = await perform(next?.accessToken ?? '');
    }

    dynamic decodedBody;
    Map<String, dynamic> body = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        decodedBody = jsonDecode(response.body);
        if (decodedBody is Map<String, dynamic>) {
          body = decodedBody;
        }
      } catch (_) {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          throw const FacultyServiceException('Invalid response from backend.');
        }
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    throw FacultyServiceException(
      _extractErrorMessage(
        body: body,
        rawBody: response.body,
        statusCode: response.statusCode,
        decodedBody: decodedBody,
      ),
    );
  }

  String _extractErrorMessage({
    required Map<String, dynamic> body,
    required String rawBody,
    required int statusCode,
    required dynamic decodedBody,
  }) {
    if (body['detail'] != null && body['detail'].toString().trim().isNotEmpty) {
      return body['detail'].toString();
    }

    final preferredKeys = <String>['username', 'hall_id', 'floor_id', 'block_id', 'non_field_errors'];
    for (final key in preferredKeys) {
      final value = body[key];
      if (value is List && value.isNotEmpty) {
        return value.first.toString();
      }
      if (value is String && value.trim().isNotEmpty) {
        return value;
      }
    }

    for (final entry in body.entries) {
      final value = entry.value;
      if (value is List && value.isNotEmpty) {
        return value.first.toString();
      }
      if (value is String && value.trim().isNotEmpty) {
        return value;
      }
    }
    if (decodedBody is List && decodedBody.isNotEmpty) {
      return decodedBody.first.toString();
    }

    final plain = rawBody.trim();
    if (plain.isNotEmpty) {
      return plain.length > 220 ? '${plain.substring(0, 220)}...' : plain;
    }

    return 'Request failed (HTTP $statusCode).';
  }
}
