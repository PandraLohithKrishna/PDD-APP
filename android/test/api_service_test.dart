import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bpass/screens/route_planner_screen.dart';
import 'package:bpass/services/api_service.dart';
import 'package:bpass/services/secure_vault.dart';

void main() {
  setUp(() {
    SecureVault.setBackendForTesting(InMemoryEncryptedVaultBackend());
  });

  tearDown(() {
    ApiService.resetClient();
    ApiService.clearAllTokens();
    SecureVault.resetBackend();
  });

  group('Route states coverage', () {
    test('RoutePlannerScreen covers all 28 backend states', () {
      expect(RoutePlannerScreen.supportedStates.length, 28);
      expect(RoutePlannerScreen.supportedStates.toSet().length, 28);

      const previouslyMissing = [
        'Arunachal Pradesh',
        'Manipur',
        'Meghalaya',
        'Mizoram',
        'Nagaland',
        'Sikkim',
        'Tripura',
        'Uttarakhand',
      ];
      for (final state in previouslyMissing) {
        expect(
          RoutePlannerScreen.supportedStates,
          contains(state),
          reason: 'Missing state: $state',
        );
      }
    });
  });

  group('Document multipart upload', () {
    test('uploadDocument sends multipart fields and file on success', () async {
      late http.BaseRequest capturedRequest;

      ApiService.setClientForTesting(
        MockClient.streaming((request, bodyStream) async {
          capturedRequest = request;
          final bodyBytes = await bodyStream.toBytes();
          final bodyText = utf8.decode(bodyBytes, allowMalformed: true);
          expect(request.method, 'POST');
          expect(request.url.path.endsWith('/documents/upload'), isTrue);
          expect(bodyText, contains('MH 01 AB 1234'));
          expect(bodyText, contains('Insurance Policy'));
          expect(bodyText, contains('2028-05-01'));
          expect(bodyText, contains('policy.jpg'));

          final payload = jsonEncode({
            'status': 'success',
            'id': 42,
            'message': 'Uploaded',
            'adminStatus': 'pending',
            'documentStatus': 'valid',
            'filePath': 'uploads/policy.jpg',
          });
          return http.StreamedResponse(
            Stream.value(utf8.encode(payload)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final res = await ApiService.uploadDocument(
        vehicleNo: 'mh 01 ab 1234',
        docType: 'Insurance Policy',
        expiryDate: '2028-05-01',
        fileBytes: [1, 2, 3, 4],
        fileName: 'policy.jpg',
      );

      expect(capturedRequest, isA<http.MultipartRequest>());
      expect(res['status'], 'success');
      expect(res['id'], 42);
      expect(res['adminStatus'], 'pending');
      expect(res['offline'], isFalse);
    });

    test('uploadDocument propagates server error without faking success',
        () async {
      ApiService.setClientForTesting(
        MockClient.streaming((request, _) async {
          final payload = jsonEncode({'error': 'Expiry date required'});
          return http.StreamedResponse(
            Stream.value(utf8.encode(payload)),
            400,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final res = await ApiService.uploadDocument(
        vehicleNo: 'MH 01 AB 1234',
        docType: 'Vehicle RC',
        expiryDate: '',
        fileBytes: [10, 20],
        fileName: 'rc.jpg',
      );

      expect(res['status'], 'error');
      expect(res['offline'], isFalse);
      expect(res['message'], contains('Expiry date required'));
    });

    test('uploadDocument reports offline=true when transport fails', () async {
      ApiService.setClientForTesting(
        MockClient.streaming((_, __) async {
          throw Exception('Connection refused');
        }),
      );

      final res = await ApiService.uploadDocument(
        vehicleNo: 'MH 01 AB 1234',
        docType: 'Vehicle RC',
        expiryDate: '2028-01-01',
        fileBytes: [1, 2],
        fileName: 'rc.jpg',
      );

      expect(res['status'], 'error');
      expect(res['offline'], isTrue);
    });
  });

  group('Wallet and Transit History API', () {
    test('getWalletBalance parses numeric balance and transactions', () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          expect(
            request.url.path.contains('/wallet/balance/MH%2001%20AB%201234'),
            isTrue,
          );
          return http.Response(
            jsonEncode({
              'status': 'success',
              'balance': 4250.5,
              'transactions': [
                {
                  'amount': 2000,
                  'type': 'credit',
                  'description': 'UPI Top-Up',
                  'time': '2026-12-01 10:00',
                },
              ],
            }),
            200,
          );
        }),
      );

      final res = await ApiService.getWalletBalance('MH 01 AB 1234');
      expect(res['status'], 'success');
      expect(res['balance'], 4250.5);
      expect((res['transactions'] as List).length, 1);
    });

    test('deductToll exposes 400 insufficient balance cleanly', () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          return http.Response(
            jsonEncode({'error': 'Insufficient wallet balance'}),
            400,
          );
        }),
      );

      final res = await ApiService.deductToll(
        vehicleNo: 'MH 01 AB 1234',
        amount: 5000,
        location: 'Vapi Checkpost',
      );

      expect(res['status'], 'error');
      expect(res['statusCode'], 400);
      expect(res['message'], contains('Insufficient wallet balance'));
    });

    test('getTransitHistory parses trips list', () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'trips': [
                {
                  'id': 7,
                  'start_location': 'Gujarat',
                  'end_location': 'Mizoram',
                  'total_tax': 9200,
                  'created_at': '2026-12-09 14:30',
                  'intermediate': 'Madhya Pradesh -> Uttar Pradesh -> Bihar',
                  'checkpoint': 'Mizoram Checkpost',
                  'status': 'Cleared',
                },
              ],
            }),
            200,
          );
        }),
      );

      final res = await ApiService.getTransitHistory('MH 01 AB 1234');
      expect(res['status'], 'success');
      final trips = res['trips'] as List;
      expect(trips.length, 1);
      expect(trips.first['end_location'], 'Mizoram');
    });
  });

  group('Admin Bearer Auth', () {
    test('adminLogin stores token and attaches Bearer header on admin requests',
        () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/admin/login')) {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'token': 'signed.hmac.token',
                'admin': {'id': 1, 'username': 'admin', 'role': 'SUPER_ADMIN'},
              }),
              200,
            );
          }
          expect(request.headers['Authorization'], 'Bearer signed.hmac.token');
          return http.Response(
            jsonEncode({'status': 'success', 'documents': []}),
            200,
          );
        }),
      );

      final loginRes = await ApiService.adminLogin(
        username: 'admin',
        password: 'test-password',
      );
      expect(loginRes['status'], 'success');
      expect(ApiService.adminToken, 'signed.hmac.token');

      final docsRes = await ApiService.getAdminDocuments();
      expect(docsRes['status'], 'success');
    });

    test('admin endpoint returns unauthorized=true on HTTP 401', () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          return http.Response(
            jsonEncode(
                {'error': 'Administrator authentication token required'}),
            401,
          );
        }),
      );

      final res = await ApiService.getAdminDashboardStats();
      expect(res['status'], 'error');
      expect(res['unauthorized'], isTrue);
    });
  });

  group('Driver Bearer Auth', () {
    test(
        'apiLogin captures driver token and sends Bearer header on driver calls',
        () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/auth/login')) {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'token': 'driver.hmac.token',
                'user': {'name': 'Ravi', 'activeVehicle': 'MH 01 AB 1234'},
              }),
              200,
            );
          }
          expect(request.headers['Authorization'], 'Bearer driver.hmac.token');
          return http.Response(
            jsonEncode(
                {'status': 'success', 'balance': 1200, 'transactions': []}),
            200,
          );
        }),
      );

      final loginRes = await ApiService.apiLogin('9876543210', 'Pass1234!');
      expect(loginRes['status'], 'success');
      expect(ApiService.driverToken, 'driver.hmac.token');

      final walletRes = await ApiService.getWalletBalance('MH 01 AB 1234');
      expect(walletRes['status'], 'success');
      expect(walletRes['balance'], 1200);
    });

    test('apiLogin rejects missing/wrong password cleanly', () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['password'], 'wrong-pw');
          return http.Response(
            jsonEncode({'error': 'Invalid mobile number or password'}),
            401,
          );
        }),
      );

      final res = await ApiService.apiLogin('9876543210', 'wrong-pw');
      expect(res['status'], 'error');
      expect(res['statusCode'], 401);
      expect(ApiService.driverToken, isNull);
    });
  });

  group('Single-use QR pass and Demo ledger', () {
    test('verifyCheckpostPass surfaces 409 replay rejection cleanly', () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.url.path.contains('/qr/issue/')) {
            return http.Response(
              jsonEncode({'status': 'success', 'pass_token': 'single.use.qr'}),
              200,
            );
          }
          return http.Response(
            jsonEncode({'error': 'QR pass has already been used or expired'}),
            409,
          );
        }),
      );

      final issued = await ApiService.issueQrPass('MH 01 AB 1234');
      expect(issued['status'], 'success');
      expect(issued['pass_token'], 'single.use.qr');

      final replay = await ApiService.verifyCheckpostPass(
        vehicleNo: 'MH 01 AB 1234',
        passToken: 'single.use.qr',
      );
      expect(replay['status'], 'error');
      expect(replay['statusCode'], 409);
      expect(replay['errorType'], 'server');
    });

    test('extractDocumentDates surfaces supported=false cleanly for images',
        () async {
      ApiService.setClientForTesting(
        MockClient.streaming((request, bodyStream) async {
          expect(request.url.path.endsWith('/documents/extract-dates'), isTrue);
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                jsonEncode({
                  'status': 'success',
                  'supported': false,
                  'extractor': 'none',
                  'fromDate': null,
                  'toDate': null,
                  'documentStatus': null,
                  'message': 'Digital text PDFs only.',
                }),
              ),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final res = await ApiService.extractDocumentDates(
        fileBytes: [0xFF, 0xD8, 0xFF],
        fileName: 'scan.jpg',
      );
      expect(res['status'], 'success');
      expect(res['supported'], isFalse);
      expect(res['toDate'], isNull);
    });

    test('checkBackendHealth distinguishes reachable vs unreachable cleanly',
        () async {
      ApiService.setClientForTesting(
        MockClient((request) async {
          expect(request.url.path.endsWith('/health'), isTrue);
          return http.Response(
            jsonEncode({'status': 'ok', 'database': 'connected'}),
            200,
          );
        }),
      );

      final okRes = await ApiService.checkBackendHealth();
      expect(okRes['reachable'], isTrue);
      expect(okRes['database'], 'connected');

      ApiService.setClientForTesting(
        MockClient((_) async => throw Exception('Socket refused')),
      );
      final failRes = await ApiService.checkBackendHealth();
      expect(failRes['reachable'], isFalse);
      expect(failRes['database'], 'unreachable');
    });
  });
}
