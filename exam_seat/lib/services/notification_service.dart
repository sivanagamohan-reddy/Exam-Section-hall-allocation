import 'dart:async';
import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class NotificationServiceException implements Exception {
  const NotificationServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class NotificationDispatchResult {
  const NotificationDispatchResult({
    required this.detail,
    required this.sentCount,
    required this.skippedMissingEmail,
    required this.facultySentCount,
    required this.facultySkippedMissingEmail,
    required this.runId,
    required this.missingStudentIds,
  });

  final String detail;
  final int sentCount;
  final int skippedMissingEmail;
  final int facultySentCount;
  final int facultySkippedMissingEmail;
  final int runId;
  final List<String> missingStudentIds;

  factory NotificationDispatchResult.fromJson(Map<String, dynamic> json) {
    return NotificationDispatchResult(
      detail: (json['detail'] ?? '').toString(),
      sentCount: (json['sent_count'] ?? 0) as int,
      skippedMissingEmail: (json['skipped_missing_email'] ?? 0) as int,
      facultySentCount: (json['faculty_sent_count'] ?? 0) as int,
      facultySkippedMissingEmail: (json['faculty_skipped_missing_email'] ?? 0) as int,
      runId: (json['run_id'] ?? 0) as int,
      missingStudentIds: (json['missing_student_ids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class NotificationService {
  const NotificationService();

  Future<NotificationDispatchResult> dispatch({
    required String message,
    required bool sendEmail,
    required bool sendSeatUpdate,
  }) async {
    final body = await _authorizedJsonRequest(
      endpoint: ApiConfig.notificationsSendEndpoint,
      payload: {
        'message': message.trim(),
        'send_email': sendEmail,
        'send_seat_update': sendSeatUpdate,
      },
    );
    return NotificationDispatchResult.fromJson(body);
  }

  Future<Map<String, dynamic>> _authorizedJsonRequest({
    required String endpoint,
    required Map<String, dynamic> payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const NotificationServiceException('Session expired. Please login again.');
    }
    final uri = Uri.parse('${ApiConfig.baseUrl}$endpoint');

    Future<http.Response> perform(String token) {
      return http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 40));
    }

    http.Response response;
    try {
      response = await perform(session.accessToken);
    } on TimeoutException {
      throw const NotificationServiceException('Request timed out.');
    } on http.ClientException {
      throw const NotificationServiceException('Backend not reachable. Start Django server on port 8000.');
    }

    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const NotificationServiceException('Session expired. Please login again.');
      }
      final newSession = await TokenStorage.readSession();
      response = await perform(newSession?.accessToken ?? '');
    }

    Map<String, dynamic> body = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          body = decoded;
        }
      } catch (_) {
        throw const NotificationServiceException('Invalid response from backend.');
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    throw NotificationServiceException((body['detail'] ?? 'Notification request failed.').toString());
  }
}
