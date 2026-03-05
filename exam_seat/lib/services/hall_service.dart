import 'dart:async';
import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/token_refresh_service.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class HallServiceException implements Exception {
  const HallServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class HallBlock {
  const HallBlock({required this.id, required this.name});
  final int id;
  final String name;

  factory HallBlock.fromJson(Map<String, dynamic> json) {
    return HallBlock(
      id: (json['id'] ?? 0) as int,
      name: (json['name'] ?? '').toString(),
    );
  }
}

class HallFloor {
  const HallFloor({required this.id, required this.blockId, required this.name});
  final int id;
  final int blockId;
  final String name;

  factory HallFloor.fromJson(Map<String, dynamic> json) {
    return HallFloor(
      id: (json['id'] ?? 0) as int,
      blockId: (json['block_id'] ?? 0) as int,
      name: (json['name'] ?? '').toString(),
    );
  }
}

class HallRoom {
  const HallRoom({
    required this.id,
    required this.blockId,
    required this.floorId,
    required this.name,
  });
  final int id;
  final int blockId;
  final int floorId;
  final String name;

  factory HallRoom.fromJson(Map<String, dynamic> json) {
    return HallRoom(
      id: (json['id'] ?? 0) as int,
      blockId: (json['block_id'] ?? 0) as int,
      floorId: (json['floor_id'] ?? 0) as int,
      name: (json['name'] ?? '').toString(),
    );
  }
}

class HallLayoutItem {
  const HallLayoutItem({
    required this.hallId,
    required this.rows,
    required this.columns,
    required this.updatedAt,
  });
  final int hallId;
  final int rows;
  final int columns;
  final String updatedAt;

  factory HallLayoutItem.fromJson(Map<String, dynamic> json) {
    return HallLayoutItem(
      hallId: (json['hall_id'] ?? 0) as int,
      rows: (json['rows'] ?? 0) as int,
      columns: (json['columns'] ?? 0) as int,
      updatedAt: (json['updated_at'] ?? '').toString(),
    );
  }
}

class HallMetaData {
  const HallMetaData({
    required this.blocks,
    required this.floors,
    required this.halls,
    required this.layouts,
  });
  final List<HallBlock> blocks;
  final List<HallFloor> floors;
  final List<HallRoom> halls;
  final List<HallLayoutItem> layouts;
}

class HallService {
  const HallService();

  Future<HallMetaData> getMeta() async {
    final body = await _request(method: 'GET', endpoint: ApiConfig.hallsMetaEndpoint);
    final blocks = (body['blocks'] as List<dynamic>? ?? const [])
        .map((e) => HallBlock.fromJson(e as Map<String, dynamic>))
        .toList();
    final floors = (body['floors'] as List<dynamic>? ?? const [])
        .map((e) => HallFloor.fromJson(e as Map<String, dynamic>))
        .toList();
    final halls = (body['halls'] as List<dynamic>? ?? const [])
        .map((e) => HallRoom.fromJson(e as Map<String, dynamic>))
        .toList();
    final layouts = (body['layouts'] as List<dynamic>? ?? const [])
        .map((e) => HallLayoutItem.fromJson(e as Map<String, dynamic>))
        .toList();

    return HallMetaData(
      blocks: blocks,
      floors: floors,
      halls: halls,
      layouts: layouts,
    );
  }

  Future<HallBlock> createBlock(String name) async {
    final body = await _request(
      method: 'POST',
      endpoint: ApiConfig.hallsBlocksCreateEndpoint,
      payload: {'name': name.trim()},
    );
    return HallBlock.fromJson(body['block'] as Map<String, dynamic>);
  }

  Future<HallFloor> createFloor({required int blockId, required String name}) async {
    final body = await _request(
      method: 'POST',
      endpoint: ApiConfig.hallsFloorsCreateEndpoint,
      payload: {
        'block_id': blockId,
        'name': name.trim(),
      },
    );
    return HallFloor.fromJson(body['floor'] as Map<String, dynamic>);
  }

  Future<HallRoom> createHall({required int floorId, required String name}) async {
    final body = await _request(
      method: 'POST',
      endpoint: ApiConfig.hallsCreateEndpoint,
      payload: {
        'floor_id': floorId,
        'name': name.trim(),
      },
    );
    return HallRoom.fromJson(body['hall'] as Map<String, dynamic>);
  }

  Future<void> saveLayout({
    required int hallId,
    required int rows,
    required int columns,
  }) async {
    await _request(
      method: 'POST',
      endpoint: ApiConfig.hallsLayoutSaveEndpoint,
      payload: {
        'hall_id': hallId,
        'rows': rows,
        'columns': columns,
      },
    );
  }

  Future<void> deleteHall(int hallId) async {
    await _request(
      method: 'DELETE',
      endpoint: ApiConfig.hallDeleteEndpoint(hallId),
    );
  }

  Future<void> deleteFloor(int floorId) async {
    await _request(
      method: 'DELETE',
      endpoint: ApiConfig.hallFloorDeleteEndpoint(floorId),
    );
  }

  Future<void> deleteBlock(int blockId) async {
    await _request(
      method: 'DELETE',
      endpoint: ApiConfig.hallBlockDeleteEndpoint(blockId),
    );
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final session = await TokenStorage.readSession();
    if (session == null || session.accessToken.isEmpty) {
      throw const HallServiceException('Session expired. Please login again.');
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
          throw const HallServiceException('Unsupported method.');
      }
    }

    http.Response response;
    try {
      response = await perform(session.accessToken);
    } on TimeoutException {
      throw const HallServiceException('Request timed out.');
    } on http.ClientException {
      throw const HallServiceException('Backend not reachable. Start Django server on port 8000.');
    }

    if (response.statusCode == 401) {
      final refreshed = await TokenRefreshService.tryRefreshAccessToken();
      if (!refreshed) {
        throw const HallServiceException('Session expired. Please login again.');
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
    throw HallServiceException((body['detail'] ?? 'Hall operation failed.').toString());
  }
}
