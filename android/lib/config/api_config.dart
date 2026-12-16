import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String productionBaseUrl =
      'https://borderpass-backend.onrender.com/api';
  static const String emulatorBaseUrl = 'http://10.0.2.2:5000/api';
  static const String localBaseUrl = 'http://localhost:5000/api';

  static const String _dartDefineBaseUrl =
      String.fromEnvironment('API_BASE_URL');
  static const String _dartDefineEnv = String.fromEnvironment('API_ENV');
  static const String _dartDefineWebBaseUrl =
      String.fromEnvironment('WEB_BASE_URL');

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

  static String get explicitBaseUrlOverride => _dartDefineBaseUrl.trim();

  static bool get hasIgnoredExplicitOverride => false;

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
    if (env == 'local') return 'USB Reverse (localhost)';
    if (env == 'prod' || env == 'production') return 'Production HTTPS';
    if (env == 'emulator') return 'Android Emulator (10.0.2.2)';
    return isRelease ? 'Production HTTPS' : 'Emulator Default (10.0.2.2)';
  }

  /// Resolves the backend API base URL.
  ///
  /// Precedence:
  /// 1. Explicit `API_BASE_URL` (e.g. Wi-Fi IP `http://192.168.x.x:5000/api`)
  /// 2. `API_ENV=local` -> `http://localhost:5000/api`
  /// 3. `API_ENV=emulator|prod|production`
  /// 4. Build default: Release -> HTTPS production, Debug -> Android Emulator `10.0.2.2`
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
    if (env == 'local') {
      return localBaseUrl;
    }

    if (env == 'prod' || env == 'production') {
      return productionBaseUrl;
    }
    if (env == 'emulator') {
      return emulatorBaseUrl;
    }

    return isRelease ? productionBaseUrl : emulatorBaseUrl;
  }

  /// Resolves the web origin hosting `/verify/<vehicleNo>` for QR scans.
  /// Mirrors `QRScanner.jsx` (`resolveQrOrigin`): when running locally,
  /// uses the laptop's LAN/Hotspot IP from `/api/network-info` on port 5173
  /// so Google Lens on any phone on the same Wi-Fi/hotspot opens the verifier page.
  static String resolveVerifyWebOrigin({
    String? explicitWebUrl,
    String? apiBaseUrl,
    String? lanIp,
  }) {
    final trimmedWeb = (explicitWebUrl ?? '').trim();
    if (trimmedWeb.isNotEmpty) {
      return trimmedWeb.replaceAll(RegExp(r'/+$'), '');
    }

    final apiUri = Uri.tryParse((apiBaseUrl ?? baseUrl).trim());
    final trimmedLan = (lanIp ?? '').trim();
    if (trimmedLan.isNotEmpty &&
        trimmedLan != '127.0.0.1' &&
        trimmedLan != 'localhost' &&
        (apiUri == null || apiUri.scheme == 'http')) {
      return 'http://$trimmedLan:5173';
    }

    if (apiUri != null && apiUri.scheme == 'http' && apiUri.host.isNotEmpty) {
      final host = apiUri.host == '10.0.2.2' ? 'localhost' : apiUri.host;
      return 'http://$host:5173';
    }

    if (apiUri != null && apiUri.scheme == 'https' && apiUri.host.isNotEmpty) {
      return 'https://${apiUri.host}${apiUri.hasPort ? ':${apiUri.port}' : ''}';
    }

    return 'http://localhost:5173';
  }

  /// Builds the exact same `/verify/<VEHICLE>?token=<TOKEN>` URL encoded by the website QR.
  static String buildQrVerifyUrl({
    required String vehicleNo,
    String? passToken,
    String? lanIp,
    String? explicitWebUrl,
    String? apiBaseUrl,
  }) {
    final cleanPlate = vehicleNo.trim().toUpperCase();
    final encodedPlate = Uri.encodeComponent(cleanPlate);
    final origin = resolveVerifyWebOrigin(
      explicitWebUrl: explicitWebUrl ?? _dartDefineWebBaseUrl,
      apiBaseUrl: apiBaseUrl ?? baseUrl,
      lanIp: lanIp,
    );
    final trimmedToken = (passToken ?? '').trim();
    final query = trimmedToken.isNotEmpty
        ? '?token=${Uri.encodeQueryComponent(trimmedToken)}'
        : '';
    return '$origin/verify/$encodedPlate$query';
  }
}
