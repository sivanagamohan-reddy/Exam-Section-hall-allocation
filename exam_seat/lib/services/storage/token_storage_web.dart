// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'token_storage_platform.dart';

class _WebTokenStoragePlatform implements TokenStoragePlatform {
  @override
  Future<void> write(String key, String value) async {
    html.window.localStorage[key] = value;
  }

  @override
  Future<void> clear() async {
    html.window.localStorage.remove('access_token');
    html.window.localStorage.remove('refresh_token');
    html.window.localStorage.remove('role');
    html.window.localStorage.remove('username');
  }
}

TokenStoragePlatform createTokenStoragePlatform() => _WebTokenStoragePlatform();

