import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';

abstract class SecureVaultBackend {
  Future<void> putSecret(String key, String value);
  Future<String?> getSecret(String key);
  Future<void> deleteSecret(String key);
  Future<void> writeDocFile(String userScope, String docKey, Uint8List bytes);
  Future<Uint8List?> readDocFile(String userScope, String docKey);
  Future<void> clearUserDocs(String userScope);
  Future<void> clearAll();
}

class MethodChannelSecureVaultBackend implements SecureVaultBackend {
  static const MethodChannel _channel =
      MethodChannel('borderpass/secure_vault');

  @override
  Future<void> putSecret(String key, String value) async {
    await _channel.invokeMethod('putSecret', {'key': key, 'value': value});
  }

  @override
  Future<String?> getSecret(String key) async {
    try {
      return await _channel.invokeMethod<String>('getSecret', {'key': key});
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> deleteSecret(String key) async {
    try {
      await _channel.invokeMethod('deleteSecret', {'key': key});
    } on MissingPluginException {
      // Ignore on unsupported host platforms
    }
  }

  @override
  Future<void> writeDocFile(
      String userScope, String docKey, Uint8List bytes) async {
    await _channel.invokeMethod('writeDocFile', {
      'userScope': userScope,
      'docKey': docKey,
      'bytes': bytes,
    });
  }

  @override
  Future<Uint8List?> readDocFile(String userScope, String docKey) async {
    try {
      return await _channel.invokeMethod<Uint8List>('readDocFile', {
        'userScope': userScope,
        'docKey': docKey,
      });
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> clearUserDocs(String userScope) async {
    try {
      await _channel.invokeMethod('clearUserDocs', {'userScope': userScope});
    } on MissingPluginException {
      // Ignore on host tests
    }
  }

  @override
  Future<void> clearAll() async {
    try {
      await _channel.invokeMethod('clearAll');
    } on MissingPluginException {
      // Ignore on host tests
    }
  }
}

/// Test backend that simulates Android Keystore encryption & strict user-scope isolation.
class InMemoryEncryptedVaultBackend implements SecureVaultBackend {
  final Uint8List _ephemeralKey = Uint8List.fromList(
    List<int>.generate(32, (_) => Random.secure().nextInt(256)),
  );
  final Map<String, Uint8List> _secrets = {};
  final Map<String, Map<String, Uint8List>> _scopedDocs = {};

  Uint8List _xorSeal(Uint8List data) {
    final out = Uint8List(data.length);
    for (var i = 0; i < data.length; i++) {
      out[i] = data[i] ^ _ephemeralKey[i % _ephemeralKey.length];
    }
    return out;
  }

  /// Exposes raw stored ciphertext for tests asserting plaintext is not persisted.
  Uint8List? inspectRawDocCiphertext(String userScope, String docKey) =>
      _scopedDocs[userScope]?[docKey];

  /// Exposes raw stored secret ciphertext for tests.
  Uint8List? inspectRawSecretCiphertext(String key) => _secrets[key];

  @override
  Future<void> putSecret(String key, String value) async {
    _secrets[key] = _xorSeal(Uint8List.fromList(utf8.encode(value)));
  }

  @override
  Future<String?> getSecret(String key) async {
    final enc = _secrets[key];
    if (enc == null) return null;
    return utf8.decode(_xorSeal(enc));
  }

  @override
  Future<void> deleteSecret(String key) async {
    _secrets.remove(key);
  }

  @override
  Future<void> writeDocFile(
      String userScope, String docKey, Uint8List bytes) async {
    if (userScope.trim().isEmpty) {
      throw ArgumentError('userScope must not be empty');
    }
    final bucket =
        _scopedDocs.putIfAbsent(userScope, () => <String, Uint8List>{});
    bucket[docKey] = _xorSeal(bytes);
  }

  @override
  Future<Uint8List?> readDocFile(String userScope, String docKey) async {
    final enc = _scopedDocs[userScope]?[docKey];
    if (enc == null) return null;
    return _xorSeal(enc);
  }

  @override
  Future<void> clearUserDocs(String userScope) async {
    _scopedDocs.remove(userScope);
  }

  @override
  Future<void> clearAll() async {
    _secrets.clear();
    _scopedDocs.clear();
  }
}

class SecureVault {
  static const String _authTokenKey = 'bp_auth_token';
  static const String _userScopeKey = 'bp_user_scope';

  static SecureVaultBackend _backend = MethodChannelSecureVaultBackend();

  static void setBackendForTesting(SecureVaultBackend backend) {
    _backend = backend;
  }

  static void resetBackend() {
    _backend = MethodChannelSecureVaultBackend();
  }

  static Future<void> saveSessionCredentials({
    required String token,
    required String userScope,
  }) async {
    await _backend.putSecret(_authTokenKey, token);
    await _backend.putSecret(_userScopeKey, userScope);
  }

  static Future<String?> readAuthToken() => _backend.getSecret(_authTokenKey);

  static Future<String?> readUserScope() => _backend.getSecret(_userScopeKey);

  static Future<void> cacheDocumentBytes({
    required String userScope,
    required String docId,
    required Uint8List bytes,
  }) async {
    if (userScope.trim().isEmpty) return;
    await _backend.writeDocFile(userScope, docId, bytes);
  }

  static Future<Uint8List?> readCachedDocumentBytes({
    required String userScope,
    required String docId,
  }) async {
    if (userScope.trim().isEmpty) return null;
    return _backend.readDocFile(userScope, docId);
  }

  static Future<void> clearUserDocuments(String userScope) =>
      _backend.clearUserDocs(userScope);

  static String _metaDocKey(String vehicleNo) {
    final clean =
        vehicleNo.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '_');
    return 'meta_$clean';
  }

  static Future<void> saveDocumentMetadata({
    required String userScope,
    required String vehicleNo,
    required List<Map<String, dynamic>> documents,
  }) async {
    if (userScope.trim().isEmpty || vehicleNo.trim().isEmpty) return;
    final payload = utf8.encode(jsonEncode(documents));
    await _backend.writeDocFile(
      userScope,
      _metaDocKey(vehicleNo),
      Uint8List.fromList(payload),
    );
  }

  static Future<List<Map<String, dynamic>>?> readDocumentMetadata({
    required String userScope,
    required String vehicleNo,
  }) async {
    if (userScope.trim().isEmpty || vehicleNo.trim().isEmpty) return null;
    final bytes = await _backend.readDocFile(
      userScope,
      _metaDocKey(vehicleNo),
    );
    if (bytes == null || bytes.isEmpty) return null;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static Future<void> clearSessionAndFiles() async {
    final activeScope = await readUserScope();
    if (activeScope != null && activeScope.isNotEmpty) {
      await _backend.clearUserDocs(activeScope);
    }
    await _backend.deleteSecret(_authTokenKey);
    await _backend.deleteSecret(_userScopeKey);
    await _backend.clearAll();
  }
}
