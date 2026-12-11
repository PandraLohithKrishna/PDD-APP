import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bpass/main.dart';
import 'package:bpass/screens/documents_screen.dart';
import 'package:bpass/screens/main_scaffold.dart';
import 'package:bpass/screens/qr_scanner_screen.dart';
import 'package:bpass/screens/route_planner_screen.dart';
import 'package:bpass/screens/transit_history_screen.dart';
import 'package:bpass/screens/wallet_screen.dart';
import 'package:bpass/services/api_service.dart';
import 'package:bpass/services/secure_vault.dart';
import 'package:bpass/widgets/route_corridor_map.dart';

void main() {
  setUp(() {
    SecureVault.setBackendForTesting(InMemoryEncryptedVaultBackend());
  });

  tearDown(() {
    ApiService.resetClient();
    ApiService.clearAllTokens();
    SecureVault.resetBackend();
  });

  testWidgets(
      'AuthScreen renders Driver and Admin portals without hardcoded secrets',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BPassApp());

    expect(find.text('BorderPass'), findsOneWidget);
    expect(find.text('Unified Transit Clearance'), findsOneWidget);
    expect(find.text('Driver Portal'), findsOneWidget);
    expect(find.text('RTO Admin'), findsOneWidget);

    await tester.tap(find.text('RTO Admin'));
    await tester.pumpAndSettle();

    expect(find.text('RTO Officer Sign In'), findsOneWidget);
    expect(find.textContaining('Admin@BorderPass2026'), findsNothing);
  });

  testWidgets('MainScaffold blocks admin console without valid session token',
      (WidgetTester tester) async {
    ApiService.setClientForTesting(
      MockClient((request) async {
        return http.Response(jsonEncode({'status': 'error'}), 500);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MainScaffold(
          user: const {
            'name': 'Untrusted Client',
            'role': 'SUPER_ADMIN',
            'isAdmin': true,
            'activeVehicle': 'MH 01 AB 1234',
          },
          onLogout: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Without ApiService.adminToken set, blocks BOTH admin console and driver shell.
    expect(find.text('RTO Admin Console'), findsNothing);
    expect(find.text('Administrator Session Required'), findsOneWidget);
  });

  testWidgets(
      'MainScaffold opens AdminDashboardScreen only when adminToken present',
      (WidgetTester tester) async {
    ApiService.setAdminToken('test-hmac-token');
    ApiService.setClientForTesting(
      MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer test-hmac-token');
        if (request.url.path.endsWith('/admin/dashboard/stats')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'stats': {
                'total_vehicles': 4,
                'pending_vehicle_approvals': 1,
                'pending_document_approvals': 2,
                'expired_documents': 0,
              },
              'recent_activities': [],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 'success'}), 200);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MainScaffold(
          user: const {
            'name': 'Inspector Rao',
            'role': 'SUPER_ADMIN',
            'isAdmin': true,
            'department': 'MoRTH',
          },
          onLogout: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('RTO Admin Console'), findsOneWidget);
    expect(find.text('Total Fleet'), findsOneWidget);
  });

  testWidgets(
      'RoutePlannerScreen parses backend route object, distance, transit states, and acts',
      (WidgetTester tester) async {
    ApiService.setClientForTesting(
      MockClient((request) async {
        final payload = jsonEncode({
          'status': 'success',
          'total_tax': 5200,
          'vehicle_type': 'Heavy Wheeler',
          'intermediate_states': ['Madhya Pradesh', 'Sikkim'],
          'route': {
            'distance': '1,400 km',
            'duration': '18 hrs',
            'totalEstimatedTax': '₹5,200',
            'states': [
              {
                'name': 'Gujarat',
                'tax': 'Paid (Home State)',
                'status': 'green',
                'type': 'Origin',
                'numericTax': 0,
              },
              {
                'name': 'Sikkim',
                'tax': '₹800 / trip',
                'status': 'yellow',
                'type': 'Transit',
                'numericTax': 800,
              },
              {
                'name': 'Maharashtra',
                'tax': '₹2,800 / trip',
                'status': 'red',
                'type': 'Destination',
                'numericTax': 2800,
              },
            ],
          },
          'tax_breakdown': [
            {
              'state': 'Maharashtra',
              'tax': 2800,
              'type': 'Destination',
              'act': 'Maharashtra Motor Vehicles Tax Act',
            },
          ],
        });
        return http.Response.bytes(
          utf8.encode(payload),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RoutePlannerScreen(vehicleNo: 'MH 01 AB 1234')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('28 States'), findsOneWidget);
    expect(find.text('₹5200'), findsOneWidget);
    expect(find.textContaining('1,400 km'), findsOneWidget);
    expect(find.textContaining('Madhya Pradesh -> Sikkim'), findsOneWidget);
    expect(find.text('Maharashtra Motor Vehicles Tax Act'), findsOneWidget);
  });

  testWidgets(
      'DocumentsScreen renders all 5 website categories including PUC and Fitness',
      (WidgetTester tester) async {
    expect(
        DocumentsScreen.supportedCategories,
        containsAll([
          'Vehicle RC',
          'Insurance Policy',
          'National Permit',
          'Pollution Under Control (PUC)',
          'Fitness Certificate',
        ]));

    ApiService.setClientForTesting(
      MockClient((request) async {
        return http.Response(
          jsonEncode({
            'status': 'success',
            'documents': [
              {
                'id': 1,
                'name': 'Insurance Policy',
                'status': 'valid',
                'expiry': '2028-05-01',
                'admin_status': 'rejected',
                'rejection_reason': 'Unreadable scan',
                'file_path': 'uploads/ins.jpg',
              },
              {
                'id': 2,
                'name': 'Pollution Under Control (PUC)',
                'status': 'valid',
                'expiry': '2027-09-15',
                'admin_status': 'approved',
                'file_path': 'uploads/puc.pdf',
              },
            ],
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: DocumentsScreen(vehicleNo: 'MH 01 AB 1234'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Vehicle RC'), findsOneWidget);
    expect(find.text('Insurance Policy'), findsOneWidget);
    expect(find.text('National Permit'), findsOneWidget);
    expect(find.text('Pollution Under Control (PUC)'), findsOneWidget);
    expect(find.text('Fitness Certificate'), findsOneWidget);
    expect(find.text('RTO REJECTED'), findsOneWidget);
    expect(find.text('Rejection reason: Unreadable scan'), findsOneWidget);
    expect(find.text('View File'), findsNWidgets(2));
  });

  testWidgets(
      'QRScannerScreen renders Driver B-Pass Card with 5 compliance nodes and handles fresh pass issuance',
      (WidgetTester tester) async {
    ApiService.setClientForTesting(
      MockClient((request) async {
        if (request.url.path.contains('/compliance/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'vehicle': 'MH 01 AB 1234',
              'compliance_status': 'valid',
              'driver_name': 'Ravi',
              'pass_token': 'initial.qr.token',
            }),
            200,
          );
        }
        if (request.url.path.contains('/documents/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'documents': [
                {
                  'name': 'Vehicle RC',
                  'status': 'valid',
                  'admin_status': 'approved',
                  'expiry': '2029-01-01'
                },
                {
                  'name': 'Pollution Under Control (PUC)',
                  'status': 'expiring',
                  'admin_status': 'approved',
                  'expiry': '2026-12-20'
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.contains('/qr/issue/')) {
          return http.Response(
            jsonEncode({'status': 'success', 'pass_token': 'fresh.qr.token'}),
            200,
          );
        }
        return http.Response(
            jsonEncode({'status': 'success', 'vehicles': []}), 200);
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: QRScannerScreen(vehicleNo: 'MH 01 AB 1234'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Digital B-Pass & Verification'), findsOneWidget);
    expect(find.text('Registration Certificate (RC)'), findsOneWidget);
    expect(find.text('Pollution Under Control (PUC)'), findsOneWidget);
    expect(find.text('Fitness Certificate'), findsOneWidget);

    await tester.ensureVisible(find.text('Issue Fresh Single-Use QR'));
    await tester.tap(find.text('Issue Fresh Single-Use QR'));
    await tester.pumpAndSettle();

    expect(find.text('Issued fresh single-use QR pass (5-min expiry).'),
        findsOneWidget);
  });

  testWidgets('WalletScreen and TransitHistoryScreen display live API data',
      (WidgetTester tester) async {
    ApiService.setClientForTesting(
      MockClient((request) async {
        if (request.url.path.contains('/wallet/balance/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'balance': 3500,
              'transactions': [
                {
                  'amount': 500,
                  'type': 'debit',
                  'description': 'Toll at Vapi Checkpost',
                  'time': '2026-12-09',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.contains('/trips/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'trips': [
                {
                  'id': 1,
                  'start_location': 'Gujarat',
                  'end_location': 'Tripura',
                  'total_tax': 7400,
                  'created_at': '2026-12-09',
                  'intermediate': 'Assam',
                  'checkpoint': 'Tripura Checkpost',
                  'status': 'Cleared',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WalletScreen(vehicleNo: 'MH 01 AB 1234')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₹3500.00'), findsOneWidget);
    expect(find.text('Demo / Test Ledger'), findsOneWidget);
    expect(find.text('Toll at Vapi Checkpost'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TransitHistoryScreen(vehicleNo: 'MH 01 AB 1234')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gujarat -> Tripura'), findsOneWidget);
    expect(find.text('₹7400'), findsNWidgets(2));
    expect(find.text('Transit via: Assam'), findsOneWidget);
  });

  test('buildGoogleMapsEmbedUrl matches website embed URL format', () {
    expect(
      buildGoogleMapsEmbedUrl(const []),
      'https://maps.google.com/maps?q=India&t=m&hl=en&output=embed',
    );
    expect(
      buildGoogleMapsEmbedUrl(const ['Gujarat']),
      'https://maps.google.com/maps?q=Gujarat%2C%20India&t=m&hl=en&output=embed',
    );
    expect(
      buildGoogleMapsEmbedUrl(
          const ['Gujarat', 'Madhya Pradesh', 'Maharashtra']),
      'https://maps.google.com/maps?saddr=Gujarat%2C%20India&daddr=Madhya%20Pradesh%2C%20India+to:Maharashtra%2C%20India&t=m&hl=en&output=embed',
    );
  });

  testWidgets(
      'RoutePlannerScreen displays corridor map and clears stale map on state change',
      (WidgetTester tester) async {
    int analyzeCount = 0;
    ApiService.setClientForTesting(
      MockClient((request) async {
        analyzeCount++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final dest = body['destination']?.toString() ?? 'Maharashtra';
        final inter =
            dest == 'Kerala' ? ['Karnataka', 'Tamil Nadu'] : ['Madhya Pradesh'];
        final payload = jsonEncode({
          'status': 'success',
          'total_tax': dest == 'Kerala' ? 6100 : 3200,
          'vehicle_type': 'Heavy Wheeler',
          'intermediate_states': inter,
          'route': {
            'distance': '1,200 km',
            'duration': '16 hrs',
            'states': [
              {
                'name': body['start'],
                'type': 'Origin',
                'status': 'green',
                'tax': 'Paid'
              },
              {
                'name': dest,
                'type': 'Destination',
                'status': 'red',
                'tax': '₹3,200'
              },
            ],
          },
          'tax_breakdown': [
            {
              'state': dest,
              'tax': dest == 'Kerala' ? 6100 : 3200,
              'type': 'Destination',
              'act': '$dest MV Tax Act',
            },
          ],
        });
        return http.Response.bytes(
          utf8.encode(payload),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RoutePlannerScreen(
            vehicleNo: 'MH 01 AB 1234',
            mapBuilder: (_, embedUrl, routeStates) => Text('MAP:$embedUrl'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(analyzeCount, 1);
    expect(
        find.textContaining('MAP:https://maps.google.com/maps?saddr=Gujarat'),
        findsOneWidget);
    expect(find.text('Maharashtra MV Tax Act'), findsOneWidget);

    // Change Destination state to Kerala -> stale map & tax breakdown must disappear immediately.
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kerala').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('MAP:'), findsNothing);
    expect(find.text('Maharashtra MV Tax Act'), findsNothing);
    expect(find.textContaining('Tap Analyze Journey to load the route map'),
        findsOneWidget);

    // Tap Analyze Journey -> updates both map URL and breakdown for Kerala.
    await tester.tap(find.text('Analyze Journey'));
    await tester.pumpAndSettle();

    expect(analyzeCount, 2);
    expect(find.textContaining('Kerala%2C%20India'), findsOneWidget);
    expect(find.text('Kerala MV Tax Act'), findsOneWidget);
  });

  testWidgets(
      'DocumentsScreen uses encrypted offline metadata when offline, but surfaces 500 errors cleanly',
      (WidgetTester tester) async {
    await SecureVault.saveDocumentMetadata(
      userScope: 'vehicle:MH 01 AB 1234',
      vehicleNo: 'MH 01 AB 1234',
      documents: [
        {
          'id': 9,
          'name': 'Vehicle RC',
          'status': 'valid',
          'expiry': '2029-11-30',
          'admin_status': 'approved',
        },
      ],
    );

    // 1. Network unreachable -> offline encrypted metadata fallback renders with notice.
    ApiService.setClientForTesting(
      MockClient((_) async => throw Exception('Socket refused')),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: DocumentsScreen(vehicleNo: 'MH 01 AB 1234'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Offline Vault Active'), findsOneWidget);
    expect(find.text('2029-11-30'), findsOneWidget);

    // 2. Real HTTP 500 schema/server error -> must NOT be masked as offline success.
    ApiService.setClientForTesting(
      MockClient((_) async => http.Response(
            jsonEncode({
              'error':
                  "1054 (42S22): Unknown column 'wallet_balance' in 'field list'"
            }),
            500,
          )),
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Server Request Error'), findsOneWidget);
    expect(find.textContaining('1054'), findsOneWidget);
  });
}
