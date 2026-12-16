import 'package:flutter/foundation.dart';

/// Runtime configuration.
///
/// The backend URL can be provided at build time:
///   flutter build apk --dart-define=BACKEND_URL=https://api.example.com
/// It can also be changed at runtime from the login/settings UI.
class AppConfig {
  static const String buildBackendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: '',
  );

  static const String appName = 'TikePay';
  static const String slogan = 'Dicta, suma y cobra.';

  static String get defaultBackendUrl {
    if (buildBackendUrl.isNotEmpty) return buildBackendUrl;
    if (kIsWeb) return 'http://localhost:8000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Android emulator alias for the host machine.
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }

  static String normalizeBackendUrl(String input) {
    var value = input.trim();
    if (value.isEmpty) return defaultBackendUrl;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'http://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }
}
