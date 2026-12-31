import 'package:flutter/foundation.dart';

abstract final class AppConfig {
  static const _url = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_url.isEmpty) {
      if (kReleaseMode) {
        throw StateError('Build with --dart-define=API_BASE_URL=https://...');
      }
      return 'http://10.0.2.2:8000/api/v1';
    }
    if (kReleaseMode && !_url.startsWith('https://')) {
      throw StateError('API_BASE_URL must use https');
    }
    return _url;
  }
}
