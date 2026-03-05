import 'package:exam_seat/models/user_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StoredSession {
  const StoredSession({
    required this.accessToken,
    required this.refreshToken,
    required this.role,
    required this.username,
  });

  final String accessToken;
  final String refreshToken;
  final String role;
  final String username;
}

class TokenStorage {
  TokenStorage._();

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static Future<void> saveSession(UserSession session) async {
    final data = <String, String>{
      'access_token': session.accessToken,
      'refresh_token': session.refreshToken,
      'role': session.role,
      'username': session.username,
    };

    if (kIsWeb) {
      await _writeToPrefs(data);
      return;
    }

    try {
      for (final entry in data.entries) {
        await _secureStorage.write(key: entry.key, value: entry.value);
      }
    } catch (_) {
      // Fallback avoids authentication failure when secure storage plugin is unavailable.
      await _writeToPrefs(data);
    }
  }

  static Future<void> clear() async {
    if (!kIsWeb) {
      try {
        await _secureStorage.deleteAll();
        return;
      } catch (_) {
        // Fall through to prefs cleanup.
      }
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    await prefs.remove('role');
    await prefs.remove('username');
  }

  static Future<StoredSession?> readSession() async {
    final prefs = await SharedPreferences.getInstance();

    if (kIsWeb) {
      return _fromPrefs(prefs);
    }

    try {
      final accessToken = await _secureStorage.read(key: 'access_token') ?? '';
      final refreshToken = await _secureStorage.read(key: 'refresh_token') ?? '';
      final role = await _secureStorage.read(key: 'role') ?? '';
      final username = await _secureStorage.read(key: 'username') ?? '';

      if (accessToken.isNotEmpty && role.isNotEmpty) {
        return StoredSession(
          accessToken: accessToken,
          refreshToken: refreshToken,
          role: role,
          username: username,
        );
      }
    } catch (_) {
      // Fall through to prefs fallback.
    }

    return _fromPrefs(prefs);
  }

  static StoredSession? _fromPrefs(SharedPreferences prefs) {
    final accessToken = prefs.getString('access_token') ?? '';
    final refreshToken = prefs.getString('refresh_token') ?? '';
    final role = prefs.getString('role') ?? '';
    final username = prefs.getString('username') ?? '';

    if (accessToken.isEmpty || role.isEmpty) {
      return null;
    }

    return StoredSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      role: role,
      username: username,
    );
  }

  static Future<void> saveAccessToken(String accessToken) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('access_token', accessToken);
      return;
    }

    try {
      await _secureStorage.write(key: 'access_token', value: accessToken);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('access_token', accessToken);
    }
  }

  static Future<void> _writeToPrefs(Map<String, String> data) async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in data.entries) {
      await prefs.setString(entry.key, entry.value);
    }
  }
}
