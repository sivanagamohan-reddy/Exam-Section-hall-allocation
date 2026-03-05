import 'package:flutter/foundation.dart';

class ApiConfig {
  ApiConfig._();

  // Android emulator cannot use localhost to reach host machine Django server.
  // Physical device testing should use your PC LAN IP instead.
  static String get baseUrl {
    if (kIsWeb) return 'http://localhost:8000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }

  static const String loginEndpoint = '/api/auth/login/';
  static const String tokenRefreshEndpoint = '/api/auth/token/refresh/';
  static const String meEndpoint = '/api/auth/me/';
  static const String usersCreateEndpoint = '/api/auth/users/create/';
  static const String usersSearchEndpoint = '/api/auth/users/search/';
  static const String usersRemovedEndpoint = '/api/auth/users/removed/';
  static const String coordinatorPermissionsEndpoint = '/api/auth/permissions/coordinator/';
  static const String facultyMetaEndpoint = '/api/auth/faculty/meta/';
  static const String facultyAssignEndpoint = '/api/auth/faculty/assign/';
  static const String facultyUnassignEndpoint = '/api/auth/faculty/unassign/';
  static const String notificationsSendEndpoint = '/api/auth/notifications/send/';
  static const String studentsTemplateEndpoint = '/api/auth/students/template/';
  static const String studentsImportEndpoint = '/api/auth/students/import/';
  static const String studentsExportEndpoint = '/api/auth/students/export/';
  static const String studentsRegistryEndpoint = '/api/auth/students/registry/';
  static const String studentsRemoveEndpoint = '/api/auth/students/remove/';
  static const String studentsRemovedEndpoint = '/api/auth/students/removed/';
  static const String subjectsEndpoint = '/api/auth/subjects/';
  static const String hallsMetaEndpoint = '/api/auth/halls/meta/';
  static const String hallsBlocksCreateEndpoint = '/api/auth/halls/blocks/create/';
  static const String hallsFloorsCreateEndpoint = '/api/auth/halls/floors/create/';
  static const String hallsCreateEndpoint = '/api/auth/halls/create/';
  static const String hallsLayoutSaveEndpoint = '/api/auth/halls/layouts/save/';
  static const String seatAllocationPreviewEndpoint = '/api/auth/seat-allocation/preview/';
  static const String seatAllocationInitializeEndpoint = '/api/auth/seat-allocation/initialize/';
  static const String seatAllocationStatusEndpoint = '/api/auth/seat-allocation/status/';
  static const String seatAllocationRemoveEndpoint = '/api/auth/seat-allocation/remove/';
  static const String invigilatorMyHallEndpoint = '/api/invigilator/my-hall';
  static const String invigilatorHallLayoutEndpoint = '/api/invigilator/hall-layout';
  static const String invigilatorStudentsEndpoint = '/api/invigilator/students';
  static const String invigilatorSearchEndpoint = '/api/invigilator/search';
  static const String invigilatorDownloadSeatingChartEndpoint = '/api/invigilator/download-seating-chart';
  static const String invigilatorDownloadStudentsPdfEndpoint = '/api/invigilator/download-students-pdf';
  static const String invigilatorDownloadLayoutPdfEndpoint = '/api/invigilator/download-layout-pdf';

  static String userUpdateEndpoint(int userId) => '/api/auth/users/$userId/update/';
  static String userRemoveEndpoint(int userId) => '/api/auth/users/$userId/remove/';
  static String subjectDeleteEndpoint(int subjectId) => '/api/auth/subjects/$subjectId/';
  static String studentRevokeEndpoint(int removedId) => '/api/auth/students/removed/$removedId/revoke/';
  static String hallDeleteEndpoint(int hallId) => '/api/auth/halls/$hallId/delete/';
  static String hallFloorDeleteEndpoint(int floorId) => '/api/auth/halls/floors/$floorId/delete/';
  static String hallBlockDeleteEndpoint(int blockId) => '/api/auth/halls/blocks/$blockId/delete/';
  static String seatAllocationRunDetailEndpoint(int runId) => '/api/auth/seat-allocation/runs/$runId/';
  static String seatAllocationRunAllocatedPdfEndpoint(int runId) =>
      '/api/auth/seat-allocation/runs/$runId/allocated-layout.pdf';
  static String seatAllocationRunUnallocatedCsvEndpoint(int runId) =>
      '/api/auth/seat-allocation/runs/$runId/unallocated.csv';
}
