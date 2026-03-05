import 'dart:async';
import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/file_downloader.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class SeatAllocationException implements Exception {
  const SeatAllocationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SeatAllocationPreview {
  const SeatAllocationPreview({
    required this.totalStudents,
    required this.seatCapacity,
    required this.freeSeats,
    required this.allocatable,
    required this.notAllocatable,
    required this.remainingSeats,
    required this.sufficient,
    required this.requiresProceed,
    required this.constraintViolationsCount,
  });

  final int totalStudents;
  final int seatCapacity;
  final int freeSeats;
  final int allocatable;
  final int notAllocatable;
  final int remainingSeats;
  final bool sufficient;
  final bool requiresProceed;
  final int constraintViolationsCount;

  factory SeatAllocationPreview.fromJson(Map<String, dynamic> json) {
    return SeatAllocationPreview(
      totalStudents: (json['total_students'] ?? 0) as int,
      seatCapacity: (json['seat_capacity'] ?? 0) as int,
      freeSeats: (json['free_seats'] ?? 0) as int,
      allocatable: (json['allocatable'] ?? 0) as int,
      notAllocatable: (json['not_allocatable'] ?? 0) as int,
      remainingSeats: (json['remaining_seats'] ?? 0) as int,
      sufficient: (json['sufficient'] ?? false) as bool,
      requiresProceed: (json['requires_proceed'] ?? false) as bool,
      constraintViolationsCount: (json['constraint_violations_count'] ?? 0) as int,
    );
  }
}

class AllocationStudentItem {
  const AllocationStudentItem({
    required this.studentId,
    required this.studentName,
    required this.subjectCode,
    required this.blockName,
    required this.floorName,
    required this.hallName,
    required this.seatLabel,
  });

  final String studentId;
  final String studentName;
  final String subjectCode;
  final String blockName;
  final String floorName;
  final String hallName;
  final String seatLabel;

  factory AllocationStudentItem.fromJson(Map<String, dynamic> json) {
    return AllocationStudentItem(
      studentId: (json['student_id'] ?? '').toString(),
      studentName: (json['student_name'] ?? '').toString(),
      subjectCode: (json['subject_code'] ?? '').toString(),
      blockName: (json['block_name'] ?? '').toString(),
      floorName: (json['floor_name'] ?? '').toString(),
      hallName: (json['hall_name'] ?? '').toString(),
      seatLabel: (json['seat_label'] ?? '').toString(),
    );
  }
}

class UnallocatedStudentItem {
  const UnallocatedStudentItem({
    required this.studentId,
    required this.studentName,
    required this.subjectCode,
  });

  final String studentId;
  final String studentName;
  final String subjectCode;

  factory UnallocatedStudentItem.fromJson(Map<String, dynamic> json) {
    return UnallocatedStudentItem(
      studentId: (json['student_id'] ?? '').toString(),
      studentName: (json['student_name'] ?? '').toString(),
      subjectCode: (json['subject_code'] ?? '').toString(),
    );
  }
}

class SeatAllocationStatusResult {
  const SeatAllocationStatusResult({
    required this.allocated,
    required this.unallocated,
    required this.allocatedCount,
    required this.unallocatedCount,
    required this.latestRunId,
  });

  final List<AllocationStudentItem> allocated;
  final List<UnallocatedStudentItem> unallocated;
  final int allocatedCount;
  final int unallocatedCount;
  final int latestRunId;

  factory SeatAllocationStatusResult.fromJson(Map<String, dynamic> json) {
    return SeatAllocationStatusResult(
      allocated: (json['allocated_students'] as List<dynamic>? ?? const [])
          .map((e) => AllocationStudentItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      unallocated: (json['unallocated_students'] as List<dynamic>? ?? const [])
          .map((e) => UnallocatedStudentItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      allocatedCount: (json['allocated_count'] ?? 0) as int,
      unallocatedCount: (json['unallocated_count'] ?? 0) as int,
      latestRunId: (json['latest_run_id'] ?? 0) as int,
    );
  }
}

class SeatAllocationRunResult {
  const SeatAllocationRunResult({
    required this.runId,
    required this.allocatedCount,
    required this.unallocatedCount,
    required this.violationCount,
    required this.requiresProceed,
    required this.allocated,
    required this.unallocated,
  });

  final int runId;
  final int allocatedCount;
  final int unallocatedCount;
  final int violationCount;
  final bool requiresProceed;
  final List<AllocationStudentItem> allocated;
  final List<UnallocatedStudentItem> unallocated;

  factory SeatAllocationRunResult.fromJson(Map<String, dynamic> json) {
    final run = (json['run'] as Map<String, dynamic>? ?? const {});
    return SeatAllocationRunResult(
      runId: (run['id'] ?? 0) as int,
      allocatedCount: (run['allocated_count'] ?? 0) as int,
      unallocatedCount: (run['unallocated_count'] ?? 0) as int,
      violationCount: (run['constraint_violations_count'] ?? 0) as int,
      requiresProceed: (json['requires_proceed'] ?? false) as bool,
      allocated: (json['allocated'] as List<dynamic>? ?? const [])
          .map((e) => AllocationStudentItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      unallocated: (json['unallocated_students'] as List<dynamic>? ?? const [])
          .map((e) => UnallocatedStudentItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class SeatAllocationRemoveResult {
  const SeatAllocationRemoveResult({
    required this.detail,
    required this.removedCount,
  });

  final String detail;
  final int removedCount;

  factory SeatAllocationRemoveResult.fromJson(Map<String, dynamic> json) {
    return SeatAllocationRemoveResult(
      detail: (json['detail'] ?? '').toString(),
      removedCount: (json['removed_count'] ?? 0) as int,
    );
  }
}

class SeatAllocationService {
  const SeatAllocationService();

  Future<SeatAllocationPreview> preview({
    required List<String> departments,
    required List<String> semesters,
    required List<String> subjects,
    required List<int> blockIds,
    required List<int> floorIds,
    required List<int> hallIds,
    required DateTime examDate,
    required String examSession,
  }) async {
    final body = await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.seatAllocationPreviewEndpoint,
      payload: _payload(
        departments: departments,
        semesters: semesters,
        subjects: subjects,
        blockIds: blockIds,
        floorIds: floorIds,
        hallIds: hallIds,
        examDate: examDate,
        examSession: examSession,
        proceed: false,
      ),
    );
    return SeatAllocationPreview.fromJson(body);
  }

  Future<SeatAllocationRunResult> initialize({
    required List<String> departments,
    required List<String> semesters,
    required List<String> subjects,
    required List<int> blockIds,
    required List<int> floorIds,
    required List<int> hallIds,
    required DateTime examDate,
    required String examSession,
    required bool proceed,
  }) async {
    final body = await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.seatAllocationInitializeEndpoint,
      payload: _payload(
        departments: departments,
        semesters: semesters,
        subjects: subjects,
        blockIds: blockIds,
        floorIds: floorIds,
        hallIds: hallIds,
        examDate: examDate,
        examSession: examSession,
        proceed: proceed,
      ),
    );

    if ((body['run'] as Map<String, dynamic>?) == null) {
      return SeatAllocationRunResult(
        runId: 0,
        allocatedCount: (body['allocatable'] ?? 0) as int,
        unallocatedCount: (body['not_allocatable'] ?? 0) as int,
        violationCount: (body['constraint_violations_count'] ?? 0) as int,
        requiresProceed: (body['requires_proceed'] ?? false) as bool,
        allocated: const [],
        unallocated: const [],
      );
    }
    return SeatAllocationRunResult.fromJson(body);
  }

  Future<SeatAllocationRunResult> getRunDetail(int runId) async {
    final body = await _authorizedJsonRequest(
      method: 'GET',
      endpoint: ApiConfig.seatAllocationRunDetailEndpoint(runId),
    );
    final run = (body['run'] as Map<String, dynamic>? ?? const {});
    final allocated = (body['allocated'] as List<dynamic>? ?? const [])
        .map((e) => AllocationStudentItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return SeatAllocationRunResult(
      runId: (run['id'] ?? 0) as int,
      allocatedCount: (run['allocated_count'] ?? 0) as int,
      unallocatedCount: (run['unallocated_count'] ?? 0) as int,
      violationCount: (run['constraint_violations_count'] ?? 0) as int,
      requiresProceed: false,
      allocated: allocated,
      unallocated: const [],
    );
  }

  Future<SeatAllocationStatusResult> getFilteredStatus({
    required DateTime examDate,
    required String examSession,
    String? department,
    String? semester,
    String? subject,
  }) async {
    final query = Uri(queryParameters: {
      'exam_date': '${examDate.year}-${examDate.month.toString().padLeft(2, '0')}-${examDate.day.toString().padLeft(2, '0')}',
      'exam_session': examSession.contains('Morning') ? 'Morning' : 'Afternoon',
      if ((department ?? '').trim().isNotEmpty && (department ?? '').trim() != 'None') 'department': department!.trim(),
      if ((semester ?? '').trim().isNotEmpty && (semester ?? '').trim() != 'None') 'semester': semester!.trim(),
      if ((subject ?? '').trim().isNotEmpty && (subject ?? '').trim() != 'None') 'subject': subject!.trim(),
    }).query;
    final endpoint = '${ApiConfig.seatAllocationStatusEndpoint}?$query';
    final body = await _authorizedJsonRequest(method: 'GET', endpoint: endpoint);
    return SeatAllocationStatusResult.fromJson(body);
  }

  Future<void> downloadAllocatedPdf(int runId) async {
    final response = await _authorizedGet(ApiConfig.seatAllocationRunAllocatedPdfEndpoint(runId));
    final ok = await saveBytesAsFile(
      bytes: response.bodyBytes,
      filename: 'allocated_layout_run_$runId.pdf',
      mimeType: 'application/pdf',
    );
    if (!ok) {
      throw const SeatAllocationException('File save is not supported on this platform.');
    }
  }

  Future<void> downloadUnallocatedCsv(int runId) async {
    final response = await _authorizedGet(ApiConfig.seatAllocationRunUnallocatedCsvEndpoint(runId));
    final ok = await saveBytesAsFile(
      bytes: response.bodyBytes,
      filename: 'unallocated_run_$runId.xlsx',
      mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    if (!ok) {
      throw const SeatAllocationException('File save is not supported on this platform.');
    }
  }

  Future<SeatAllocationRemoveResult> removeByHallSlot({
    required int blockId,
    required int floorId,
    required int hallId,
    required DateTime examDate,
    required String examSession,
  }) async {
    final session = examSession.contains('Morning') ? 'Morning' : 'Afternoon';
    final body = await _authorizedJsonRequest(
      method: 'POST',
      endpoint: ApiConfig.seatAllocationRemoveEndpoint,
      payload: {
        'block_id': blockId,
        'floor_id': floorId,
        'hall_id': hallId,
        'exam_date': '${examDate.year}-${examDate.month.toString().padLeft(2, '0')}-${examDate.day.toString().padLeft(2, '0')}',
        'exam_session': session,
      },
    );
    return SeatAllocationRemoveResult.fromJson(body);
  }

  Map<String, dynamic> _payload({
    required List<String> departments,
    required List<String> semesters,
    required List<String> subjects,
    required List<int> blockIds,
    required List<int> floorIds,
    required List<int> hallIds,
    required DateTime examDate,
    required String examSession,
    required bool proceed,
  }) {
    final session = examSession.contains('Morning') ? 'Morning' : 'Afternoon';
    return {
      'departments': departments,
      'semesters': semesters,
      'subjects': subjects,
      'block_ids': blockIds,
      'floor_ids': floorIds,
      'hall_ids': hallIds,
      'exam_date': '${examDate.year}-${examDate.month.toString().padLeft(2, '0')}-${examDate.day.toString().padLeft(2, '0')}',
      'exam_session': session,
      'proceed': proceed,
    };
  }

  Future<http.Response> _authorizedGet(String endpoint) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const SeatAllocationException('Session expired. Please login again.');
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
      throw const SeatAllocationException('Request timed out.');
    } on http.ClientException {
      throw const SeatAllocationException('Backend not reachable. Start Django server on port 8000.');
    }

    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const SeatAllocationException('Session expired. Please login again.');
      }
      final next = await TokenStorage.readSession();
      response = await perform(next?.accessToken ?? '');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    throw const SeatAllocationException('Download failed.');
  }

  Future<Map<String, dynamic>> _authorizedJsonRequest({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const SeatAllocationException('Session expired. Please login again.');
    }
    final uri = Uri.parse('${ApiConfig.baseUrl}$endpoint');

    Future<http.Response> perform(String token) {
      final headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      switch (method) {
        case 'POST':
          return http.post(uri, headers: headers, body: jsonEncode(payload ?? const {})).timeout(const Duration(seconds: 30));
        case 'GET':
          return http.get(uri, headers: headers).timeout(const Duration(seconds: 30));
        default:
          throw const SeatAllocationException('Unsupported method.');
      }
    }

    http.Response response;
    try {
      response = await perform(session.accessToken);
    } on TimeoutException {
      throw const SeatAllocationException('Request timed out.');
    } on http.ClientException {
      throw const SeatAllocationException('Backend not reachable. Start Django server on port 8000.');
    }

    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const SeatAllocationException('Session expired. Please login again.');
      }
      final next = await TokenStorage.readSession();
      response = await perform(next?.accessToken ?? '');
    }

    final body = response.body.isNotEmpty ? (jsonDecode(response.body) as Map<String, dynamic>) : <String, dynamic>{};
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    throw SeatAllocationException((body['detail'] ?? 'Seat allocation request failed.').toString());
  }
}
