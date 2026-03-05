import 'dart:convert';

import 'package:exam_seat/config/api_config.dart';
import 'package:exam_seat/services/token_storage.dart';
import 'package:http/http.dart' as http;

class TokenRefreshService {
  TokenRefreshService._();

  static Future<bool> tryRefreshAccessToken() async {
    final session = await TokenStorage.readSession();
    if (session == null || session.refreshToken.isEmpty) {
      return false;
    }

    final urls = <String>[
      '${ApiConfig.baseUrl}${ApiConfig.tokenRefreshEndpoint}',
    ];
    if (ApiConfig.baseUrl.contains('localhost')) {
      urls.add('${ApiConfig.baseUrl.replaceFirst('localhost', '127.0.0.1')}${ApiConfig.tokenRefreshEndpoint}');
    } else if (ApiConfig.baseUrl.contains('127.0.0.1')) {
      urls.add('${ApiConfig.baseUrl.replaceFirst('127.0.0.1', 'localhost')}${ApiConfig.tokenRefreshEndpoint}');
    }

    for (final url in urls.toSet()) {
      try {
        final response = await http
            .post(
              Uri.parse(url),
              headers: const {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode({'refresh': session.refreshToken}),
            )
            .timeout(const Duration(seconds: 20));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final body = response.body.isNotEmpty
              ? (jsonDecode(response.body) as Map<String, dynamic>)
              : <String, dynamic>{};
          final newAccess = (body['access'] ?? '').toString();
          if (newAccess.isNotEmpty) {
            await TokenStorage.saveAccessToken(newAccess);
            return true;
          }
        }
      } catch (_) {
        // Try next URL variant.
      }
    }
    return false;
  }
}
