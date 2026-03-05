import 'dart:convert';
import 'dart:typed_data';
import 'dart:async';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/file_downloader.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class StudentImportException implements Exception {
  const StudentImportException(this.message);
  final String message;

  @override
  String toString() => message;
}

class StudentImportResult {
  const StudentImportResult({
    required this.createdCount,
    required this.updatedCount,
    required this.skippedCount,
    required this.skippedStudentIds,
    required this.invalidRows,
  });

  final int createdCount;
  final int updatedCount;
  final int skippedCount;
  final List<String> skippedStudentIds;
  final List<String> invalidRows;

  factory StudentImportResult.fromJson(Map<String, dynamic> json) {
    final skipped = (json['skipped_student_ids'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final invalid = (json['invalid_rows'] as List<dynamic>? ?? const []).map((e) {
      if (e is Map<String, dynamic>) {
        final row = e['row']?.toString() ?? '-';
        final error = e['error']?.toString() ?? 'Invalid row';
        return 'Row $row: $error';
      }
      return e.toString();
    }).toList();

    return StudentImportResult(
      createdCount: (json['created_count'] ?? 0) as int,
      updatedCount: (json['updated_count'] ?? 0) as int,
      skippedCount: (json['skipped_count'] ?? 0) as int,
      skippedStudentIds: skipped,
      invalidRows: invalid,
    );
  }
}

class RemovedStudentItem {
  const RemovedStudentItem({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.email,
    required this.department,
    required this.semester,
    required this.removedAt,
  });

  final int id;
  final String studentId;
  final String studentName;
  final String email;
  final String department;
  final String semester;
  final String removedAt;

  factory RemovedStudentItem.fromJson(Map<String, dynamic> json) {
    return RemovedStudentItem(
      id: (json['id'] ?? 0) as int,
      studentId: (json['student_id'] ?? '').toString(),
      studentName: (json['student_name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      semester: (json['semester'] ?? '').toString(),
      removedAt: (json['removed_at'] ?? '').toString(),
    );
  }
}

class StudentRegistryItem {
  const StudentRegistryItem({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.email,
    required this.department,
    required this.semester,
    required this.subjectCode,
    required this.subjectName,
    required this.examDate,
    required this.examSession,
  });

  final int id;
  final String studentId;
  final String studentName;
  final String email;
  final String department;
  final String semester;
  final String subjectCode;
  final String subjectName;
  final String examDate;
  final String examSession;

  factory StudentRegistryItem.fromJson(Map<String, dynamic> json) {
    return StudentRegistryItem(
      id: (json['id'] ?? 0) as int,
      studentId: (json['student_id'] ?? '').toString(),
      studentName: (json['student_name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      semester: (json['semester'] ?? '').toString(),
      subjectCode: (json['subject_code'] ?? '').toString(),
      subjectName: (json['subject_name'] ?? '').toString(),
      examDate: (json['exam_date'] ?? '').toString(),
      examSession: (json['exam_session'] ?? '').toString(),
    );
  }
}

class StudentImportService {
  const StudentImportService();

  Future<void> downloadTemplate() async {
    final response = await _authorizedGet(ApiConfig.studentsTemplateEndpoint);
    final bytes = response.bodyBytes;
    final ok = await saveBytesAsFile(
      bytes: bytes,
      filename: 'student_template.xlsx',
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    if (!ok) {
      throw const StudentImportException(
        'Template downloaded from server, but file save is not supported on this platform.',
      );
    }
  }

  Future<StudentImportResult> uploadExcel({
    required Uint8List fileBytes,
    required String fileName,
    String? selectedDepartment,
    String? selectedSemester,
    String? selectedSubjectName,
    String? selectedSubjectCode,
    String? selectedExamDate,
    String? selectedExamSession,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const StudentImportException('Session expired. Please login again.');
    }

    StudentImportException? lastError;
    for (final endpointUrl in _candidateEndpointUrls(ApiConfig.studentsImportEndpoint)) {
      try {
        final uri = Uri.parse(endpointUrl);

        Future<http.Response> perform(String token) async {
          final request = http.MultipartRequest('POST', uri)
            ..headers['Authorization'] = 'Bearer $token'
            ..headers['Accept'] = 'application/json'
            ..files.add(http.MultipartFile.fromBytes('file', fileBytes, filename: fileName));

          _addOptionalField(request, 'selected_department', selectedDepartment);
          _addOptionalField(request, 'selected_semester', selectedSemester);
          _addOptionalField(request, 'selected_subject_name', selectedSubjectName);
          _addOptionalField(request, 'selected_subject_code', selectedSubjectCode);
          _addOptionalField(request, 'selected_exam_date', selectedExamDate);
          _addOptionalField(request, 'selected_exam_session', selectedExamSession);

          final streamed = await request.send().timeout(const Duration(seconds: 60));
          return http.Response.fromStream(streamed);
        }

        http.Response response = await perform(session.accessToken);
        if (response.statusCode == 401) {
          final refreshed = await TokenRefreshService.tryRefreshAccessToken();
          if (!refreshed) {
            throw const StudentImportException('Session expired. Please login again.');
          }
          final newSession = await TokenStorage.readSession();
          response = await perform(newSession?.accessToken ?? '');
        }

        final body = response.body.isNotEmpty
            ? (jsonDecode(response.body) as Map<String, dynamic>)
            : <String, dynamic>{};

        if (response.statusCode < 200 || response.statusCode >= 300) {
          final detail = (body['detail'] ?? 'Student import failed.').toString();
          throw StudentImportException(detail);
        }
        return StudentImportResult.fromJson(body);
      } on http.ClientException {
        lastError = const StudentImportException(
          'Backend not reachable. Start Django server on port 8000 and verify CORS.',
        );
      } on TimeoutException {
        lastError = const StudentImportException(
          'Request timed out. Check backend server/network and try again.',
        );
      }
    }
    throw lastError ??
        const StudentImportException('Student import failed due to network error.');
  }

  Future<void> removeStudent({
    required String studentId,
    required String confirmStudentId,
  }) async {
    final body = await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.studentsRemoveEndpoint,
      payload: {
        'student_id': studentId.trim(),
        'confirm_student_id': confirmStudentId.trim(),
      },
    );

    final detail = (body['detail'] ?? '').toString();
    if (detail.isEmpty) {
      throw const StudentImportException('Student remove operation failed.');
    }
  }

  Future<List<RemovedStudentItem>> getRemovedStudents() async {
    final body = await _authorizedJsonRequest(
      method: 'GET',
      endpoint: ApiConfig.studentsRemovedEndpoint,
    );
    final items = (body['removed_students'] as List<dynamic>? ?? const [])
        .map((e) => RemovedStudentItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return items;
  }

  Future<void> revokeRemovedStudent(int removedId) async {
    await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.studentRevokeEndpoint(removedId),
      payload: const {},
    );
  }

  Future<void> exportRegistry({
    required String format,
    String? department,
    String? semester,
    String? subjectName,
    String? examSession,
    String? examDate,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const StudentImportException('Session expired. Please login again.');
    }

    final queryParameters = <String, String>{
      'file_type': format,
      if ((department ?? '').trim().isNotEmpty) 'department': department!.trim(),
      if ((semester ?? '').trim().isNotEmpty) 'semester': semester!.trim(),
      if ((subjectName ?? '').trim().isNotEmpty) 'subject_name': subjectName!.trim(),
      if ((examSession ?? '').trim().isNotEmpty) 'exam_session': examSession!.trim(),
      if ((examDate ?? '').trim().isNotEmpty) 'exam_date': examDate!.trim(),
    };

    final endpointWithQuery = '${ApiConfig.studentsExportEndpoint}?${Uri(queryParameters: queryParameters).query}';

    final response = await _authorizedGet(endpointWithQuery);
    final bytes = response.bodyBytes;
    final isCsv = format.toLowerCase() == 'csv';
    final ok = await saveBytesAsFile(
      bytes: bytes,
      filename: isCsv ? 'students_registry.csv' : 'students_registry.xlsx',
      mimeType: isCsv
          ? 'text/csv'
          : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    if (!ok) {
      throw const StudentImportException(
        'Export downloaded from server, but file save is not supported on this platform.',
      );
    }
  }

  Future<List<StudentRegistryItem>> getRegistryStudents({
    String? department,
    String? semester,
    String? subjectName,
    String? examSession,
    String? examDate,
    String? search,
  }) async {
    final queryParameters = <String, String>{
      if ((department ?? '').trim().isNotEmpty) 'department': department!.trim(),
      if ((semester ?? '').trim().isNotEmpty) 'semester': semester!.trim(),
      if ((subjectName ?? '').trim().isNotEmpty) 'subject_name': subjectName!.trim(),
      if ((examSession ?? '').trim().isNotEmpty) 'exam_session': examSession!.trim(),
      if ((examDate ?? '').trim().isNotEmpty) 'exam_date': examDate!.trim(),
      if ((search ?? '').trim().isNotEmpty) 'search': search!.trim(),
    };

    final endpointWithQuery =
        '${ApiConfig.studentsRegistryEndpoint}?${Uri(queryParameters: queryParameters).query}';
    final body = await _authorizedJsonRequest(method: 'GET', endpoint: endpointWithQuery);

    final items = (body['students'] as List<dynamic>? ?? const [])
        .map((e) => StudentRegistryItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return items;
  }

  Future<http.Response> _authorizedGet(String endpoint) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const StudentImportException('Session expired. Please login again.');
    }

    StudentImportException? lastError;
    for (final endpointUrl in _candidateEndpointUrls(endpoint)) {
      try {
        final uri = Uri.parse(endpointUrl);
        Future<http.Response> perform(String token) async {
          return http.get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          ).timeout(const Duration(seconds: 30));
        }

        http.Response response = await perform(session.accessToken);
        if (response.statusCode == 401) {
          final refreshed = await TokenRefreshService.tryRefreshAccessToken();
          if (!refreshed) {
            throw const StudentImportException('Session expired. Please login again.');
          }
          final newSession = await TokenStorage.readSession();
          response = await perform(newSession?.accessToken ?? '');
        }

        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response;
        }

        Map<String, dynamic> body = <String, dynamic>{};
        try {
          if (response.body.isNotEmpty) {
            body = jsonDecode(response.body) as Map<String, dynamic>;
          }
        } catch (_) {}
        final detail = (body['detail'] ?? 'Request failed.').toString();
        throw StudentImportException(detail);
      } on http.ClientException {
        lastError = const StudentImportException(
          'Backend not reachable. Start Django server on port 8000 and verify CORS.',
        );
      } on TimeoutException {
        lastError = const StudentImportException(
          'Request timed out. Check backend server/network and try again.',
        );
      }
    }
    throw lastError ??
        const StudentImportException('Request failed due to network error.');
  }

  Future<Map<String, dynamic>> _authorizedJsonRequest({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const StudentImportException('Session expired. Please login again.');
    }

    StudentImportException? lastError;
    for (final endpointUrl in _candidateEndpointUrls(endpoint)) {
      try {
        final uri = Uri.parse(endpointUrl);
        Future<http.Response> perform(String token) async {
          final headers = {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          };
          switch (method) {
            case 'POST':
              return http
                  .post(uri, headers: headers, body: jsonEncode(payload ?? const {}))
                  .timeout(const Duration(seconds: 30));
            case 'GET':
              return http.get(uri, headers: headers).timeout(const Duration(seconds: 30));
            default:
              throw const StudentImportException('Unsupported request method.');
          }
        }

        http.Response response = await perform(session.accessToken);
        if (response.statusCode == 401) {
          final refreshed = await TokenRefreshService.tryRefreshAccessToken();
          if (!refreshed) {
            throw const StudentImportException('Session expired. Please login again.');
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

        final detail = (body['detail'] ?? 'Request failed.').toString();
        throw StudentImportException(detail);
      } on http.ClientException {
        lastError = const StudentImportException(
          'Backend not reachable. Start Django server on port 8000 and verify CORS.',
        );
      } on TimeoutException {
        lastError = const StudentImportException(
          'Request timed out. Check backend server/network and try again.',
        );
      }
    }
    throw lastError ??
        const StudentImportException('Request failed due to network error.');
  }

  List<String> _candidateEndpointUrls(String endpoint) {
    final primary = '${ApiConfig.baseUrl}$endpoint';
    final urls = <String>[primary];
    if (ApiConfig.baseUrl.contains('127.0.0.1')) {
      urls.add(primary.replaceFirst('127.0.0.1', 'localhost'));
    } else if (ApiConfig.baseUrl.contains('localhost')) {
      urls.add(primary.replaceFirst('localhost', '127.0.0.1'));
    }
    return urls.toSet().toList();
  }

  void _addOptionalField(http.MultipartRequest request, String key, String? value) {
    final v = (value ?? '').trim();
    if (v.isNotEmpty) {
      request.fields[key] = v;
    }
  }
}
