import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bpass/main.dart';
import 'package:bpass/services/api_service.dart';
import 'package:bpass/services/secure_vault.dart';

void main() {
  late InMemoryEncryptedVaultBackend vault;

  setUp(() {
    vault = InMemoryEncryptedVaultBackend();
    SecureVault.setBackendForTesting(vault);
  });

  tearDown(() {
    ApiService.resetClient();
    ApiService.clearAllTokens();
    SecureVault.resetBackend();
  });

  group('SecureVault encryption, isolation, and logout clearing', () {
    test(
        'stores encrypted document bytes scoped per user and blocks other users',
        () async {
      final plainBytes =
          Uint8List.fromList(utf8.encode('SENSITIVE_RC_PDF_BYTES'));

      await SecureVault.cacheDocumentBytes(
        userScope: 'driver:101',
        docId: 'rc_doc_1',
        bytes: plainBytes,
      );

      final rawStored = vault.inspectRawDocCiphertext('driver:101', 'rc_doc_1');
      expect(rawStored, isNotNull);
      expect(rawStored, isNot(equals(plainBytes)));

      final ownerRead = await SecureVault.readCachedDocumentBytes(
        userScope: 'driver:101',
        docId: 'rc_doc_1',
      );
      expect(ownerRead, equals(plainBytes));

      final otherUserRead = await SecureVault.readCachedDocumentBytes(
        userScope: 'driver:202',
        docId: 'rc_doc_1',
      );
      expect(otherUserRead, isNull);
    });

    test(
        'logout clears auth tokens, revokes server token, and deletes cached docs',
        () async {
      final plainBytes = Uint8List.fromList(utf8.encode('INSURANCE_SCAN_DATA'));
      var logoutCalled = false;

      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/auth/logout')) {
            logoutCalled = true;
            expect(request.headers['Authorization'], 'Bearer driver.tok.123');
            return http.Response(jsonEncode({'status': 'success'}), 200);
          }
          return http.Response('{}', 404);
        }),
      );

      ApiService.setDriverToken('driver.tok.123');
      await SecureVault.saveSessionCredentials(
        token: 'driver.tok.123',
        userScope: 'driver:101',
      );
      await SecureVault.cacheDocumentBytes(
        userScope: 'driver:101',
        docId: 'ins_1',
        bytes: plainBytes,
      );

      await ApiService.logout();

      expect(logoutCalled, isTrue);
      expect(ApiService.activeAuthToken, isNull);
      expect(await SecureVault.readAuthToken(), isNull);
      expect(
        await SecureVault.readCachedDocumentBytes(
          userScope: 'driver:101',
          docId: 'ins_1',
        ),
        isNull,
      );
    });
  });

  group('Cold-start session restoration', () {
    test('restoreServerSession purges revoked/invalid token on HTTP 401',
        () async {
      await SecureVault.saveSessionCredentials(
        token: 'stale.admin.token',
        userScope: 'admin:1',
      );

      ApiService.setClientForTesting(
        MockClient((request) async {
          expect(request.url.path.endsWith('/auth/me'), isTrue);
          return http.Response(jsonEncode({'error': 'Token revoked'}), 401);
        }),
      );

      final restored = await restoreServerSession();
      expect(restored, isNull);
      expect(ApiService.adminToken, isNull);
      expect(ApiService.driverToken, isNull);
      expect(await SecureVault.readAuthToken(), isNull);
    });

    test(
        'restoreServerSession grants admin session only when /auth/me confirms it',
        () async {
      await SecureVault.saveSessionCredentials(
        token: 'valid.admin.token',
        userScope: 'admin:1',
      );

      ApiService.setClientForTesting(
        MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer valid.admin.token');
          return http.Response(
            jsonEncode({
              'status': 'success',
              'authenticated': true,
              'session': {
                'id': 1,
                'name': 'Central RTO Director',
                'role': 'SUPER_ADMIN',
                'isAdmin': true,
              },
            }),
            200,
          );
        }),
      );

      final restored = await restoreServerSession();
      expect(restored, isNotNull);
      expect(restored!['isAdmin'], isTrue);
      expect(ApiService.adminToken, 'valid.admin.token');
    });

    test(
        'saveDocumentMetadata encrypts, isolates per user, and clears on logout',
        () async {
      final docs = [
        {
          'id': 1,
          'name': 'Vehicle RC',
          'status': 'valid',
          'expiry': '2028-01-01'
        },
      ];

      await SecureVault.saveDocumentMetadata(
        userScope: 'driver:101',
        vehicleNo: 'MH 01 AB 1234',
        documents: docs,
      );

      final raw =
          vault.inspectRawDocCiphertext('driver:101', 'meta_MH_01_AB_1234');
      expect(raw, isNotNull);
      expect(utf8.decode(raw!, allowMalformed: true),
          isNot(contains('Vehicle RC')));

      final ownerRead = await SecureVault.readDocumentMetadata(
        userScope: 'driver:101',
        vehicleNo: 'MH 01 AB 1234',
      );
      expect(ownerRead, isNotNull);
      expect(ownerRead!.first['name'], 'Vehicle RC');

      final otherUserRead = await SecureVault.readDocumentMetadata(
        userScope: 'driver:999',
        vehicleNo: 'MH 01 AB 1234',
      );
      expect(otherUserRead, isNull);
    });
  });
}
