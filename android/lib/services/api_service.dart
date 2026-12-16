import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'secure_vault.dart';

class ApiService {
  static const Duration requestTimeout = Duration(seconds: 10);

  static String get baseUrl => ApiConfig.baseUrl;

  static http.Client _client = http.Client();
  static String? _adminToken;
  static String? _driverToken;

  /// Allows unit tests to inject a mock HTTP client.
  static void setClientForTesting(http.Client client) {
    _client = client;
  }

  /// Resets the HTTP client back to the default implementation.
  static void resetClient() {
    _client = http.Client();
  }

  static String? get adminToken => _adminToken;
  static String? get driverToken => _driverToken;
  static String? get activeAuthToken => _adminToken ?? _driverToken;

  static void setAdminToken(String? token) {
    _adminToken = (token == null || token.trim().isEmpty) ? null : token.trim();
  }

  static void setDriverToken(String? token) {
    _driverToken =
        (token == null || token.trim().isEmpty) ? null : token.trim();
  }

  static void clearAdminToken() {
    _adminToken = null;
  }

  static void clearAllTokens() {
    _adminToken = null;
    _driverToken = null;
  }

  static Map<String, String> _jsonHeaders({bool requireAdminAuth = false}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final token = requireAdminAuth ? _adminToken : activeAuthToken;
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Map<String, String> _authOnlyHeaders() {
    final token = activeAuthToken;
    if (token == null) return const {};
    return {'Authorization': 'Bearer $token'};
  }

  static Map<String, dynamic> _decodeResponse(
    http.Response response, {
    String defaultError = 'Server error occurred.',
  }) {
    Map<String, dynamic> decoded = {};
    if (response.bodyBytes.isNotEmpty) {
      try {
        final rawBody = utf8.decode(response.bodyBytes, allowMalformed: true);
        final raw = jsonDecode(rawBody);
        if (raw is Map<String, dynamic>) {
          decoded = Map<String, dynamic>.from(raw);
        }
      } catch (_) {
        decoded = {};
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      decoded.putIfAbsent('status', () => 'success');
      decoded['offline'] = false;
      decoded['statusCode'] = response.statusCode;
      return decoded;
    }

    final bool isAuthError =
        response.statusCode == 401 || response.statusCode == 403;
    final String? serverMsg =
        decoded['message']?.toString() ?? decoded['error']?.toString();
    final String message = (serverMsg != null && serverMsg.trim().isNotEmpty)
        ? serverMsg.trim()
        : (response.statusCode == 401
            ? 'Session expired or invalid credentials. Please sign in again.'
            : '$defaultError (HTTP ${response.statusCode})');
    return {
      ...decoded,
      'status': 'error',
      'offline': false,
      'unauthorized': isAuthError,
      'errorType': isAuthError ? 'auth' : 'server',
      'statusCode': response.statusCode,
      'message': message,
      'error': message,
    };
  }

  static Map<String, dynamic> _offlineError(Object error) {
    final bool isTimeout = error is TimeoutException;
    final String message = kReleaseMode
        ? (isTimeout
            ? 'Request timed out. Check your internet connection and retry.'
            : 'Cannot connect to BorderPass server. Check your internet connection.')
        : (isTimeout
            ? 'Request timed out contacting $baseUrl. Ensure Flask is running and adb reverse is active if using USB.'
            : 'Cannot connect to backend at $baseUrl. For a USB phone run adb reverse tcp:5000 tcp:5000 with --dart-define=API_ENV=local.');
    return {
      'status': 'error',
      'offline': true,
      'unauthorized': false,
      'errorType': 'connection',
      'message': message,
      'error': error.toString(),
    };
  }

  /// Debug-only reachability check (`GET /api/health`). Returns disabled in release builds.
  static Future<Map<String, dynamic>> checkBackendHealth() async {
    if (kReleaseMode) {
      return const {'reachable': false, 'disabled': true};
    }
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/health'),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 5));
      Map<String, dynamic> decoded = {};
      if (response.bodyBytes.isNotEmpty) {
        try {
          final raw = jsonDecode(utf8.decode(response.bodyBytes));
          if (raw is Map<String, dynamic>) decoded = raw;
        } catch (_) {}
      }
      final reachable = response.statusCode >= 200 && response.statusCode < 300;
      return {
        'reachable': reachable,
        'statusCode': response.statusCode,
        'baseUrl': baseUrl,
        'modeLabel': ApiConfig.modeLabel,
        'database': decoded['database']?.toString() ??
            (reachable ? 'connected' : 'unknown'),
        'message': reachable
            ? 'Backend reachable (${decoded['database'] ?? 'ok'})'
            : 'Backend responded HTTP ${response.statusCode}',
      };
    } catch (e) {
      final isLocalUrl =
          baseUrl.contains('localhost') || baseUrl.contains('127.0.0.1');
      final hint = isLocalUrl
          ? 'Connection failed (${e.runtimeType}). Ensure Flask is listening on port 5000 and run adb reverse tcp:5000 tcp:5000 after USB reconnect/reboot.'
          : 'Connection failed (${e.runtimeType}) targeting $baseUrl.';
      return {
        'reachable': false,
        'baseUrl': baseUrl,
        'modeLabel': ApiConfig.modeLabel,
        'database': 'unreachable',
        'message': e is TimeoutException ? 'Connection timed out' : hint,
      };
    }
  }

  static Future<Map<String, dynamic>> _get(
    String path, {
    bool requireAdminAuth = false,
    String defaultError = 'Request failed',
  }) async {
    try {
      final response = await _client
          .get(
            Uri.parse('$baseUrl$path'),
            headers: _jsonHeaders(requireAdminAuth: requireAdminAuth),
          )
          .timeout(requestTimeout);
      return _decodeResponse(response, defaultError: defaultError);
    } catch (e) {
      return _offlineError(e);
    }
  }

  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool requireAdminAuth = false,
    String defaultError = 'Request failed',
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl$path'),
            headers: _jsonHeaders(requireAdminAuth: requireAdminAuth),
            body: jsonEncode(body),
          )
          .timeout(requestTimeout);
      return _decodeResponse(response, defaultError: defaultError);
    } catch (e) {
      return _offlineError(e);
    }
  }

  // --- Driver Auth & Profile ---

  static Future<Map<String, dynamic>> apiLogin(
    String phone,
    String password, {
    String? vehicleNo,
  }) async {
    final res = await _post(
      '/auth/login',
      {
        'phone': phone.trim(),
        'password': password,
        if (vehicleNo != null && vehicleNo.trim().isNotEmpty)
          'vehicleNo': vehicleNo.trim().toUpperCase(),
      },
      defaultError: 'Login failed',
    );
    if (res['status'] == 'success' && res['token'] != null) {
      _adminToken = null;
      final token = res['token'].toString();
      setDriverToken(token);
      final user = res['user'] is Map ? res['user'] as Map : const {};
      final scope =
          'driver:${user['id'] ?? user['activeVehicle'] ?? phone.trim()}';
      await SecureVault.saveSessionCredentials(token: token, userScope: scope);
    }
    return res;
  }

  static Future<Map<String, dynamic>> apiSignup({
    required String name,
    required String phone,
    required String password,
    required String vehicleNo,
    String truckType = 'Heavy Wheeler',
  }) async {
    final res = await _post(
      '/auth/signup',
      {
        'name': name.trim(),
        'phone': phone.trim(),
        'password': password,
        'vehicleNo': vehicleNo.trim().toUpperCase(),
        'truckType': truckType,
      },
      defaultError: 'Signup failed',
    );
    if (res['status'] == 'success' && res['token'] != null) {
      _adminToken = null;
      final token = res['token'].toString();
      setDriverToken(token);
      final user = res['user'] is Map ? res['user'] as Map : const {};
      final scope =
          'driver:${user['id'] ?? user['activeVehicle'] ?? phone.trim()}';
      await SecureVault.saveSessionCredentials(token: token, userScope: scope);
    }
    return res;
  }

  static Future<Map<String, dynamic>> requestPasswordReset(String phone) async {
    return _post(
      '/auth/reset-password',
      {'phone': phone.trim()},
      defaultError: 'Password reset unavailable',
    );
  }

  static Future<Map<String, dynamic>> getSessionMe() async {
    return _get(
      '/auth/me',
      defaultError: 'Session validation failed',
    );
  }

  static Future<void> logout() async {
    if (activeAuthToken != null) {
      try {
        await _post('/auth/logout', const {}, defaultError: 'Logout');
      } catch (_) {
        // Always purge client tokens & cached docs even if offline.
      }
    }
    clearAllTokens();
    await SecureVault.clearSessionAndFiles();
  }

  // --- Driver Compliance, Analytics, Documents, Wallet & Trips ---

  static Future<Map<String, dynamic>> getCompliance(String vehicleNo) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    return _get(
      '/compliance/$encoded',
      defaultError: 'Failed to load compliance status',
    );
  }

  static Future<Map<String, dynamic>> getTaxAnalytics(String vehicleNo) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    return _get(
      '/analytics/tax/$encoded',
      defaultError: 'Failed to load tax analytics',
    );
  }

  static Future<Map<String, dynamic>> getDocuments(String vehicleNo) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    return _get(
      '/documents/$encoded',
      defaultError: 'Failed to load documents',
    );
  }

  static Future<Map<String, dynamic>> extractDocumentDates({
    String? filePath,
    List<int>? fileBytes,
    String? fileName,
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/documents/extract-dates'),
      );
      request.headers.addAll(_authOnlyHeaders());
      if (fileBytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            fileBytes,
            filename: fileName ?? 'document.jpg',
          ),
        );
      } else if (filePath != null && filePath.isNotEmpty) {
        request.files.add(
          await http.MultipartFile.fromPath('file', filePath),
        );
      } else {
        return {
          'status': 'error',
          'offline': false,
          'message': 'No document file provided for date extraction.',
        };
      }
      final streamed = await _client.send(request).timeout(requestTimeout);
      final response = await http.Response.fromStream(streamed);
      return _decodeResponse(response, defaultError: 'Date extraction failed');
    } catch (e) {
      return _offlineError(e);
    }
  }

  static Future<Map<String, dynamic>> uploadDocument({
    required String vehicleNo,
    required String docType,
    required String expiryDate,
    String? fromDate,
    String? documentNumber,
    String? filePath,
    List<int>? fileBytes,
    String? fileName,
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/documents/upload'),
      );
      request.headers.addAll(_authOnlyHeaders());
      request.fields['vehicleNo'] = vehicleNo.trim().toUpperCase();
      request.fields['docType'] = docType;
      request.fields['expiryDate'] = expiryDate;
      if (fromDate != null && fromDate.trim().isNotEmpty) {
        request.fields['fromDate'] = fromDate.trim();
      }
      if (documentNumber != null && documentNumber.trim().isNotEmpty) {
        request.fields['documentNumber'] = documentNumber.trim();
      }

      if (fileBytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            fileBytes,
            filename: fileName ?? 'certificate.jpg',
          ),
        );
      } else if (filePath != null && filePath.isNotEmpty) {
        request.files.add(
          await http.MultipartFile.fromPath('file', filePath),
        );
      }

      final streamed = await _client.send(request).timeout(requestTimeout);
      final response = await http.Response.fromStream(streamed);
      return _decodeResponse(response, defaultError: 'Document upload failed');
    } catch (e) {
      return _offlineError(e);
    }
  }

  static String getDocumentFileUrl(dynamic docId) {
    return '$baseUrl/documents/file/$docId';
  }

  static Future<Map<String, dynamic>> getDocumentFileBytes(
      dynamic docId) async {
    try {
      final response = await _client
          .get(
            Uri.parse(getDocumentFileUrl(docId)),
            headers: _authOnlyHeaders(),
          )
          .timeout(requestTimeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {
          'status': 'success',
          'offline': false,
          'bytes': response.bodyBytes,
          'contentType': response.headers['content-type'] ?? '',
        };
      }
      return _decodeResponse(
        response,
        defaultError: 'Failed to load document file',
      );
    } catch (e) {
      return _offlineError(e);
    }
  }

  static Future<Map<String, dynamic>> issueQrPass(String vehicleNo) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    return _post(
      '/qr/issue/$encoded',
      const {},
      defaultError: 'Failed to issue single-use QR pass',
    );
  }

  static Future<Map<String, dynamic>> verifyCheckpostPass({
    required String vehicleNo,
    String? passToken,
  }) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    final query = (passToken != null && passToken.trim().isNotEmpty)
        ? '?token=${Uri.encodeQueryComponent(passToken.trim())}'
        : '';
    return _get(
      '/checkpost/verify/$encoded$query',
      defaultError: 'Checkpost verification failed',
    );
  }

  static Future<Map<String, dynamic>> getNetworkInfo() async {
    return _get(
      '/network-info',
      defaultError: 'Failed to resolve network info',
    );
  }

  // Kept for backward compatibility if called elsewhere; points to wallet ledger endpoint.
  static Future<Map<String, dynamic>> getWallet(String vehicleNo) =>
      getWalletBalance(vehicleNo);

  static Future<Map<String, dynamic>> getWalletBalance(String vehicleNo) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    return _get(
      '/wallet/balance/$encoded',
      defaultError: 'Failed to load wallet ledger',
    );
  }

  static Future<Map<String, dynamic>> demoCredit({
    required String vehicleNo,
    required double amount,
    String? idempotencyKey,
  }) async {
    return _post(
      '/wallet/demo-credit',
      {
        'vehicleNo': vehicleNo.trim().toUpperCase(),
        'amount': amount,
        if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
          'idempotencyKey': idempotencyKey.trim(),
      },
      defaultError: 'Demo ledger credit failed',
    );
  }

  static Future<Map<String, dynamic>> topupWallet({
    required String vehicleNo,
    required double amount,
    String? idempotencyKey,
  }) =>
      demoCredit(
        vehicleNo: vehicleNo,
        amount: amount,
        idempotencyKey: idempotencyKey,
      );

  static Future<Map<String, dynamic>> deductToll({
    required String vehicleNo,
    required double amount,
    required String location,
    String? idempotencyKey,
  }) async {
    return _post(
      '/toll/deduct',
      {
        'vehicleNo': vehicleNo.trim().toUpperCase(),
        'amount': amount,
        'location': location.trim(),
        if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
          'idempotencyKey': idempotencyKey.trim(),
      },
      defaultError: 'Ledger deduction failed',
    );
  }

  static Future<Map<String, dynamic>> analyzeRoute({
    required String start,
    required String destination,
    String? vehicleNo,
    String? truckType,
  }) async {
    return _post(
      '/route/analyze',
      {
        'start': start,
        'destination': destination,
        if (vehicleNo != null && vehicleNo.trim().isNotEmpty)
          'vehicleNo': vehicleNo.trim().toUpperCase(),
        if (truckType != null && truckType.trim().isNotEmpty)
          'truckType': truckType,
      },
      defaultError: 'Route analysis failed',
    );
  }

  static Future<Map<String, dynamic>> startTrip({
    required String vehicleNo,
    required String start,
    required String destination,
  }) async {
    return _post(
      '/trips/start',
      {
        'vehicleNo': vehicleNo.trim().toUpperCase(),
        'start': start,
        'destination': destination,
      },
      defaultError: 'Failed to log trip',
    );
  }

  static Future<Map<String, dynamic>> getTransitHistory(
      String vehicleNo) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    return _get(
      '/trips/$encoded',
      defaultError: 'Failed to load transit history',
    );
  }

  static Future<Map<String, dynamic>> getVehicles() async {
    return _get('/vehicles', defaultError: 'Failed to load vehicles');
  }

  static Future<Map<String, dynamic>> verifyDriverFace({
    required String scannedVehicle,
    required String scannedPerson,
  }) async {
    return _post(
      '/driver/verify-face',
      {
        'scannedVehicle': scannedVehicle.trim().toUpperCase(),
        'scannedPerson': scannedPerson.trim(),
      },
      defaultError: 'Driver verification check failed',
    );
  }

  // --- Admin Auth & Protected Endpoints ---

  static Future<Map<String, dynamic>> adminLogin({
    required String username,
    required String password,
  }) async {
    final result = await _post(
      '/admin/login',
      {'username': username.trim(), 'password': password},
      defaultError: 'Admin authentication failed',
    );
    if (result['status'] == 'success' && result['token'] != null) {
      _driverToken = null;
      final token = result['token'].toString();
      setAdminToken(token);
      final admin = result['admin'] is Map ? result['admin'] as Map : const {};
      final scope = 'admin:${admin['id'] ?? username.trim()}';
      await SecureVault.saveSessionCredentials(token: token, userScope: scope);
    }
    return result;
  }

  static Future<Map<String, dynamic>> getAdminDashboardStats() async {
    return _get(
      '/admin/dashboard/stats',
      requireAdminAuth: true,
      defaultError: 'Failed to load admin overview',
    );
  }

  static Future<Map<String, dynamic>> getAdminVehicles() async {
    return _get(
      '/admin/vehicles/all',
      requireAdminAuth: true,
      defaultError: 'Failed to load fleet vehicles',
    );
  }

  static Future<Map<String, dynamic>> adminVehicleAction({
    required String vehicleNo,
    required String action,
    String? remarks,
    String? adminName,
  }) async {
    final encoded = Uri.encodeComponent(vehicleNo.trim());
    return _post(
      '/admin/vehicles/$encoded/action',
      {
        'action': action,
        if (remarks != null && remarks.trim().isNotEmpty)
          'remarks': remarks.trim(),
        if (adminName != null && adminName.trim().isNotEmpty)
          'adminName': adminName.trim(),
      },
      requireAdminAuth: true,
      defaultError: 'Vehicle action failed',
    );
  }

  static Future<Map<String, dynamic>> getAdminDocuments() async {
    return _get(
      '/admin/documents',
      requireAdminAuth: true,
      defaultError: 'Failed to load document review queue',
    );
  }

  static Future<Map<String, dynamic>> adminDocumentAction({
    required dynamic docId,
    required String action,
    String? rejectionReason,
  }) async {
    return _post(
      '/admin/documents/$docId/action',
      {
        'action': action,
        if (rejectionReason != null && rejectionReason.trim().isNotEmpty)
          'rejectionReason': rejectionReason.trim(),
      },
      requireAdminAuth: true,
      defaultError: 'Document review action failed',
    );
  }

  static Future<Map<String, dynamic>> getAdminTaxRates() async {
    return _get(
      '/admin/tax-rates',
      requireAdminAuth: true,
      defaultError: 'Failed to load tax rates',
    );
  }

  static Future<Map<String, dynamic>> updateAdminTaxRate({
    required String stateName,
    required String vehicleType,
    required double taxAmount,
    String? adminName,
  }) async {
    return _post(
      '/admin/tax-rates',
      {
        'state_name': stateName.trim(),
        'vehicle_type': vehicleType.trim(),
        'tax_amount': taxAmount,
        if (adminName != null && adminName.trim().isNotEmpty)
          'adminName': adminName.trim(),
      },
      requireAdminAuth: true,
      defaultError: 'Failed to update tax rate',
    );
  }

  static Future<Map<String, dynamic>> getAdminAuditLogs() async {
    return _get(
      '/admin/audit-logs',
      requireAdminAuth: true,
      defaultError: 'Failed to load audit logs',
    );
  }
}

Uint8List? decodeDocumentBytes(dynamic raw) {
  if (raw is Uint8List) return raw;
  if (raw is List<int>) return Uint8List.fromList(raw);
  return null;
}
