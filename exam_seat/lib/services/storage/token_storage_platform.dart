abstract class TokenStoragePlatform {
  Future<void> write(String key, String value);
  Future<void> clear();
}

TokenStoragePlatform createTokenStoragePlatform() {
  throw UnsupportedError('No token storage platform implementation found.');
}
