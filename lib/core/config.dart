import 'package:flutter/foundation.dart' show kIsWeb;

class AppConfig {
  static const String _envUrl = String.fromEnvironment('API_BASE_URL');

  /// Default production API. Override with:
  /// flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000
  static String get apiBaseUrl {
    if (_envUrl.isNotEmpty) return _envUrl;
    // Live Vercel deployment
    if (kIsWeb) return 'https://scaller-002.vercel.app';
    // Android emulator → host machine local API when developing
    // For physical device / Windows, prefer production unless overridden.
    return 'https://scaller-002.vercel.app';
  }
}
