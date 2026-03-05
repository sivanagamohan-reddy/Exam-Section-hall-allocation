import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class SubjectServiceException implements Exception {
  const SubjectServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SubjectItem {
  const SubjectItem({
    required this.id,
    required this.name,
    required this.code,
    required this.department,
    required this.semester,
  });

  final int id;
  final String name;
  final String code;
  final String department;
  final String semester;

  factory SubjectItem.fromJson(Map<String, dynamic> json) {
    return SubjectItem(
      id: json['id'] as int,
      name: (json['name'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      semester: (json['semester'] ?? '').toString(),
    );
  }
}

class SubjectService {
  const SubjectService();

  Future<List<SubjectItem>> listSubjects() async {
    final body = await _request(method: 'GET', endpoint: ApiConfig.subjectsEndpoint);
    final items = (body['subjects'] as List<dynamic>? ?? const [])
        .map((e) => SubjectItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return items;
  }

  Future<List<SubjectItem>> listSubjectsForSelection({
    required String department,
    required String semester,
  }) async {
    final query = Uri(queryParameters: {
      'department': department,
      'semester': semester,
    }).query;
    final body = await _request(method: 'GET', endpoint: '${ApiConfig.subjectsEndpoint}?$query');
    final items = (body['subjects'] as List<dynamic>? ?? const [])
        .map((e) => SubjectItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return items;
  }

  Future<List<SubjectItem>> listAllSubjects() async {
    final query = Uri(queryParameters: {'all': 'true'}).query;
    final body = await _request(method: 'GET', endpoint: '${ApiConfig.subjectsEndpoint}?$query');
    final items = (body['subjects'] as List<dynamic>? ?? const [])
        .map((e) => SubjectItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return items;
  }

  Future<SubjectItem> createSubject({
    required String name,
    String? code,
    String? department,
    String? semester,
  }) async {
    final body = await _request(
      method: 'POST',
      endpoint: ApiConfig.subjectsEndpoint,
      payload: {
        'name': name.trim(),
        'code': (code ?? '').trim(),
        'department': (department ?? '').trim(),
        'semester': (semester ?? '').trim(),
      },
    );
    return SubjectItem.fromJson(body['subject'] as Map<String, dynamic>);
  }

  Future<void> deleteSubject(int id) async {
    await _request(
      method: 'DELETE',
      endpoint: ApiConfig.subjectDeleteEndpoint(id),
    );
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const SubjectServiceException('Session expired. Please login again.');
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
        case 'POST':
          return http
              .post(uri, headers: headers, body: jsonEncode(payload ?? const {}))
              .timeout(const Duration(seconds: 20));
        case 'DELETE':
          return http.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
        default:
          throw const SubjectServiceException('Unsupported method');
      }
    }

    http.Response response = await perform(session.accessToken);
    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const SubjectServiceException('Session expired. Please login again.');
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

    throw SubjectServiceException((body['detail'] ?? 'Subject operation failed.').toString());
  }
}
