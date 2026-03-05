import 'dart:async';
import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/file_downloader.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class InvigilatorException implements Exception {
  const InvigilatorException(this.message);
  final String message;

  @override
  String toString() => message;
}

class InvigilatorHallSummary {
  const InvigilatorHallSummary({
    required this.hallId,
    required this.hallName,
    required this.blockName,
    required this.floorName,
    required this.rows,
    required this.columns,
    required this.capacity,
    required this.allocatedStudents,
    required this.examDate,
    required this.examSession,
  });

  final int hallId;
  final String hallName;
  final String blockName;
  final String floorName;
  final int rows;
  final int columns;
  final int capacity;
  final int allocatedStudents;
  final String examDate;
  final String examSession;

  factory InvigilatorHallSummary.fromJson(Map<String, dynamic> json) {
    return InvigilatorHallSummary(
      hallId: (json['hall_id'] ?? 0) as int,
      hallName: (json['hall_name'] ?? '').toString(),
      blockName: (json['block_name'] ?? '').toString(),
      floorName: (json['floor_name'] ?? '').toString(),
      rows: (json['rows'] ?? 0) as int,
      columns: (json['columns'] ?? 0) as int,
      capacity: (json['capacity'] ?? 0) as int,
      allocatedStudents: (json['allocated_students'] ?? 0) as int,
      examDate: (json['exam_date'] ?? '').toString(),
      examSession: (json['exam_session'] ?? '').toString(),
    );
  }
}

class InvigilatorSeatItem {
  const InvigilatorSeatItem({
    required this.seat,
    required this.studentId,
    required this.studentName,
    required this.subject,
    required this.isAllocated,
  });

  final String seat;
  final String studentId;
  final String studentName;
  final String subject;
  final bool isAllocated;

  factory InvigilatorSeatItem.fromJson(Map<String, dynamic> json) {
    return InvigilatorSeatItem(
      seat: (json['seat'] ?? '').toString(),
      studentId: (json['student_id'] ?? '').toString(),
      studentName: (json['student'] ?? '').toString(),
      subject: (json['subject'] ?? '').toString(),
      isAllocated: (json['is_allocated'] ?? false) as bool,
    );
  }
}

class InvigilatorLayoutData {
  const InvigilatorLayoutData({
    required this.hallId,
    required this.hallName,
    required this.rows,
    required this.columns,
    required this.examDate,
    required this.examSession,
    required this.seats,
  });

  final int hallId;
  final String hallName;
  final int rows;
  final int columns;
  final String examDate;
  final String examSession;
  final List<InvigilatorSeatItem> seats;

  factory InvigilatorLayoutData.fromJson(Map<String, dynamic> json) {
    return InvigilatorLayoutData(
      hallId: (json['hall_id'] ?? 0) as int,
      hallName: (json['hall_name'] ?? '').toString(),
      rows: (json['rows'] ?? 0) as int,
      columns: (json['columns'] ?? 0) as int,
      examDate: (json['exam_date'] ?? '').toString(),
      examSession: (json['exam_session'] ?? '').toString(),
      seats: (json['seats'] as List<dynamic>? ?? const [])
          .map((e) => InvigilatorSeatItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class InvigilatorStudentItem {
  const InvigilatorStudentItem({
    required this.seat,
    required this.studentId,
    required this.studentName,
    required this.subject,
  });

  final String seat;
  final String studentId;
  final String studentName;
  final String subject;

  factory InvigilatorStudentItem.fromJson(Map<String, dynamic> json) {
    return InvigilatorStudentItem(
      seat: (json['seat'] ?? '').toString(),
      studentId: (json['student_id'] ?? '').toString(),
      studentName: (json['student_name'] ?? '').toString(),
      subject: (json['subject'] ?? '').toString(),
    );
  }
}

class InvigilatorStudentsPage {
  const InvigilatorStudentsPage({
    required this.count,
    required this.page,
    required this.pageSize,
    required this.numPages,
    required this.results,
  });

  final int count;
  final int page;
  final int pageSize;
  final int numPages;
  final List<InvigilatorStudentItem> results;

  factory InvigilatorStudentsPage.fromJson(Map<String, dynamic> json) {
    return InvigilatorStudentsPage(
      count: (json['count'] ?? 0) as int,
      page: (json['page'] ?? 1) as int,
      pageSize: (json['page_size'] ?? 50) as int,
      numPages: (json['num_pages'] ?? 1) as int,
      results: (json['results'] as List<dynamic>? ?? const [])
          .map((e) => InvigilatorStudentItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class InvigilatorSearchResult {
  const InvigilatorSearchResult({
    required this.studentId,
    required this.studentName,
    required this.subject,
    required this.hall,
    required this.seat,
    required this.examDate,
    required this.examSession,
  });

  final String studentId;
  final String studentName;
  final String subject;
  final String hall;
  final String seat;
  final String examDate;
  final String examSession;

  factory InvigilatorSearchResult.fromJson(Map<String, dynamic> json) {
    return InvigilatorSearchResult(
      studentId: (json['student_id'] ?? '').toString(),
      studentName: (json['student_name'] ?? '').toString(),
      subject: (json['subject'] ?? '').toString(),
      hall: (json['hall'] ?? '').toString(),
      seat: (json['seat'] ?? '').toString(),
      examDate: (json['exam_date'] ?? '').toString(),
      examSession: (json['exam_session'] ?? '').toString(),
    );
  }
}

class InvigilatorService {
  const InvigilatorService();

  Future<InvigilatorHallSummary> getMyHall({
    String examDate = '',
    String examSession = '',
  }) async {
    final endpoint = _withScopeQuery(ApiConfig.invigilatorMyHallEndpoint, examDate, examSession);
    final body = await _authorizedJsonRequest(method: 'GET', endpoint: endpoint);
    return InvigilatorHallSummary.fromJson(body);
  }

  Future<InvigilatorLayoutData> getHallLayout({
    String examDate = '',
    String examSession = '',
  }) async {
    final endpoint = _withScopeQuery(ApiConfig.invigilatorHallLayoutEndpoint, examDate, examSession);
    final body = await _authorizedJsonRequest(method: 'GET', endpoint: endpoint);
    return InvigilatorLayoutData.fromJson(body);
  }

  Future<InvigilatorStudentsPage> getStudents({
    String examDate = '',
    String examSession = '',
    String search = '',
    int page = 1,
    int pageSize = 25,
  }) async {
    final query = <String, String>{
      if (examDate.trim().isNotEmpty) 'exam_date': examDate.trim(),
      if (examSession.trim().isNotEmpty) 'exam_session': examSession.trim(),
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'page': '$page',
      'page_size': '$pageSize',
    };
    final endpoint = '${ApiConfig.invigilatorStudentsEndpoint}?${Uri(queryParameters: query).query}';
    final body = await _authorizedJsonRequest(method: 'GET', endpoint: endpoint);
    return InvigilatorStudentsPage.fromJson(body);
  }

  Future<InvigilatorSearchResult> searchStudent({
    String examDate = '',
    String examSession = '',
    String studentId = '',
    String studentName = '',
  }) async {
    final query = <String, String>{
      if (examDate.trim().isNotEmpty) 'exam_date': examDate.trim(),
      if (examSession.trim().isNotEmpty) 'exam_session': examSession.trim(),
      if (studentId.trim().isNotEmpty) 'student_id': studentId.trim(),
      if (studentName.trim().isNotEmpty) 'student_name': studentName.trim(),
    };
    final endpoint = '${ApiConfig.invigilatorSearchEndpoint}?${Uri(queryParameters: query).query}';
    final body = await _authorizedJsonRequest(method: 'GET', endpoint: endpoint);
    return InvigilatorSearchResult.fromJson(body);
  }

  Future<void> downloadSeatingChart({
    String examDate = '',
    String examSession = '',
  }) async {
    final endpoint = _withScopeQuery(ApiConfig.invigilatorDownloadSeatingChartEndpoint, examDate, examSession);
    final response = await _authorizedGet(endpoint);
    final ok = await saveBytesAsFile(
      bytes: response.bodyBytes,
      filename: 'invigilator_seating_chart.pdf',
      mimeType: 'application/pdf',
    );
    if (!ok) {
      throw const InvigilatorException('File save is not supported on this platform.');
    }
  }

  Future<void> downloadStudentsPdf({
    String examDate = '',
    String examSession = '',
  }) async {
    final endpoint = _withScopeQuery(ApiConfig.invigilatorDownloadStudentsPdfEndpoint, examDate, examSession);
    final response = await _authorizedGet(endpoint);
    final ok = await saveBytesAsFile(
      bytes: response.bodyBytes,
      filename: 'invigilator_student_list.pdf',
      mimeType: 'application/pdf',
    );
    if (!ok) {
      throw const InvigilatorException('File save is not supported on this platform.');
    }
  }

  Future<void> downloadLayoutPdf({
    String examDate = '',
    String examSession = '',
  }) async {
    final endpoint = _withScopeQuery(ApiConfig.invigilatorDownloadLayoutPdfEndpoint, examDate, examSession);
    final response = await _authorizedGet(endpoint);
    final ok = await saveBytesAsFile(
      bytes: response.bodyBytes,
      filename: 'invigilator_seating_layout.pdf',
      mimeType: 'application/pdf',
    );
    if (!ok) {
      throw const InvigilatorException('File save is not supported on this platform.');
    }
  }

  String _withScopeQuery(String endpoint, String examDate, String examSession) {
    final query = <String, String>{
      if (examDate.trim().isNotEmpty) 'exam_date': examDate.trim(),
      if (examSession.trim().isNotEmpty) 'exam_session': examSession.trim(),
    };
    if (query.isEmpty) {
      return endpoint;
    }
    return '$endpoint?${Uri(queryParameters: query).query}';
  }

  Future<http.Response> _authorizedGet(String endpoint) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const InvigilatorException('Session expired. Please login again.');
    }
    final uri = Uri.parse('${ApiConfig.baseUrl}$endpoint');

    Future<http.Response> perform(String token) {
      return http.get(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 30));
    }

    http.Response response;
    try {
      response = await perform(session.accessToken);
    } on TimeoutException {
      throw const InvigilatorException('Request timed out.');
    } on http.ClientException {
      throw const InvigilatorException('Backend not reachable. Start Django server on port 8000.');
    }

    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const InvigilatorException('Session expired. Please login again.');
      }
      final next = await TokenStorage.readSession();
      response = await perform(next?.accessToken ?? '');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    final message = response.body.isNotEmpty ? response.body : 'Download failed.';
    throw InvigilatorException(message);
  }

  Future<Map<String, dynamic>> _authorizedJsonRequest({
    required String method,
    required String endpoint,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const InvigilatorException('Session expired. Please login again.');
    }
    final uri = Uri.parse('${ApiConfig.baseUrl}$endpoint');

    Future<http.Response> perform(String token) {
      final headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      };
      if (method == 'GET') {
        return http.get(uri, headers: headers).timeout(const Duration(seconds: 30));
      }
      throw const InvigilatorException('Unsupported method.');
    }

    http.Response response;
    try {
      response = await perform(session.accessToken);
    } on TimeoutException {
      throw const InvigilatorException('Request timed out.');
    } on http.ClientException {
      throw const InvigilatorException('Backend not reachable. Start Django server on port 8000.');
    }

    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const InvigilatorException('Session expired. Please login again.');
      }
      final next = await TokenStorage.readSession();
      response = await perform(next?.accessToken ?? '');
    }

    Map<String, dynamic> body = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          body = decoded;
        }
      } catch (_) {
        throw const InvigilatorException('Invalid response from backend.');
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    throw InvigilatorException((body['detail'] ?? 'Request failed.').toString());
  }
}
