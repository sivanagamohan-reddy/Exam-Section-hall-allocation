import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'token_storage_platform.dart';

class _SecureTokenStoragePlatform implements TokenStoragePlatform {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  @override
  Future<void> write(String key, String value) {
    return _storage.write(key: key, value: value);
  }

  @override
  Future<void> clear() {
    return _storage.deleteAll();
  }
}

TokenStoragePlatform createTokenStoragePlatform() => _SecureTokenStoragePlatform();
