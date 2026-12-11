import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String productionBaseUrl =
      'https://borderpass-backend.onrender.com/api';
  static const String emulatorBaseUrl = 'http://10.0.2.2:5000/api';
  static const String localBaseUrl = 'http://localhost:5000/api';

  static const String _dartDefineBaseUrl =
      String.fromEnvironment('API_BASE_URL');
  static const String _dartDefineEnv = String.fromEnvironment('API_ENV');

  static String get baseUrl => resolveBaseUrl(
        explicitUrl: _dartDefineBaseUrl,
        environment: _dartDefineEnv,
        isRelease: kReleaseMode,
      );

  static String get modeLabel => resolveModeLabel(
        explicitUrl: _dartDefineBaseUrl,
        environment: _dartDefineEnv,
        isRelease: kReleaseMode,
      );

  static String resolveModeLabel({
    String? explicitUrl,
    String? environment,
    bool isRelease = false,
  }) {
    final trimmedExplicit = (explicitUrl ?? '').trim();
    if (trimmedExplicit.isNotEmpty) {
      return 'Custom API_BASE_URL';
    }
    final env = (environment ?? '').trim().toLowerCase();
    if (env == 'prod' || env == 'production') return 'Production HTTPS';
    if (env == 'local') return 'USB Reverse (localhost)';
    if (env == 'emulator') return 'Android Emulator (10.0.2.2)';
    return isRelease ? 'Production HTTPS' : 'Emulator Default (10.0.2.2)';
  }

  static String resolveBaseUrl({
    String? explicitUrl,
    String? environment,
    bool isRelease = false,
  }) {
    final trimmedExplicit = (explicitUrl ?? '').trim();
    if (trimmedExplicit.isNotEmpty) {
      return trimmedExplicit.replaceAll(RegExp(r'/+$'), '');
    }

    final env = (environment ?? '').trim().toLowerCase();
    if (env == 'prod' || env == 'production') {
      return productionBaseUrl;
    }
    if (env == 'local') {
      return localBaseUrl;
    }
    if (env == 'emulator') {
      return emulatorBaseUrl;
    }

    return isRelease ? productionBaseUrl : emulatorBaseUrl;
  }
}
