import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bpass/main.dart';
import 'package:bpass/screens/admin_dashboard_screen.dart';
import 'package:bpass/screens/dashboard_screen.dart';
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
    await tester.pumpWidget(const BPassApp(autoRestoreSession: false));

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
      'QRScannerScreen renders Driver B-Pass Card automatically without Issue Fresh button and auto-refreshes before expiry',
      (WidgetTester tester) async {
    int complianceCalls = 0;
    ApiService.setClientForTesting(
      MockClient((request) async {
        if (request.url.path.contains('/compliance/')) {
          complianceCalls++;
          return http.Response(
            jsonEncode({
              'status': 'success',
              'vehicle': 'MH 01 AB 1234',
              'compliance_status': 'valid',
              'driver_name': 'Ravi',
              'pass_token': 'auto.qr.token.$complianceCalls',
              'qr_ttl_seconds': 300,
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
        if (request.url.path.contains('/network-info')) {
          return http.Response(
            jsonEncode({'status': 'success', 'lan_ip': '192.168.1.50'}),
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
    expect(find.textContaining('Issue Fresh'), findsNothing);
    expect(find.text('Checkpost Terminal'), findsNothing);
    expect(find.text('Checkpost Plaza Terminal'), findsNothing);
    expect(find.text('Biometric Face Verify'), findsNothing);
    expect(complianceCalls, 1);

    // Advance past the transparent pre-expiry refresh window (300 - 45 = 255s).
    await tester.pump(const Duration(seconds: 260));
    await tester.pumpAndSettle();

    expect(complianceCalls, 2);

    // Dispose cleanly so the newly scheduled timer cancels before teardown.
    await tester.pumpWidget(const SizedBox.shrink());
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

  test('buildGoogleMapsIframeHtml wraps embed URL inside responsive iframe',
      () {
    final html = buildGoogleMapsIframeHtml(
      const ['Gujarat', 'Madhya Pradesh', 'Maharashtra'],
    );
    expect(html, contains('<iframe'));
    expect(
      html,
      contains(
        'src="https://maps.google.com/maps?saddr=Gujarat%2C%20India&amp;daddr=Madhya%20Pradesh%2C%20India+to:Maharashtra%2C%20India&amp;t=m&amp;hl=en&amp;output=embed"',
      ),
    );
    expect(html, contains('width: 100%'));
    expect(html, contains('height: 100%'));
  });

  test(
      'parseTaxAmount and formatTaxRupees handle num, String, null, and malformed inputs',
      () {
    expect(parseTaxAmount(2800), 2800.0);
    expect(parseTaxAmount(2800.5), 2800.5);
    expect(parseTaxAmount('2800.00'), 2800.0);
    expect(parseTaxAmount('₹7,400'), 7400.0);
    expect(parseTaxAmount(0), 0.0);
    expect(parseTaxAmount('0'), 0.0);
    expect(parseTaxAmount(null), 0.0);
    expect(parseTaxAmount('N/A'), 0.0);
    expect(parseTaxAmount(''), 0.0);
    expect(parseTaxAmount('NaN'), 0.0);

    expect(formatTaxRupees('2800.00'), '₹2800');
    expect(formatTaxRupees(2800.5), '₹2800.50');
    expect(formatTaxRupees(0), '₹0');
    expect(formatTaxRupees(null), '₹0');
    expect(formatTaxRupees('malformed'), '₹0');
  });

  testWidgets(
      'TransitHistoryScreen handles numeric, string, null, and malformed total_tax without crashing',
      (WidgetTester tester) async {
    ApiService.setClientForTesting(
      MockClient((request) async {
        if (request.url.path.contains('/trips/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'trips': [
                {
                  'id': 1,
                  'start_location': 'Gujarat',
                  'end_location': 'Maharashtra',
                  'total_tax': '2800.00',
                  'created_at': '2026-12-09',
                  'checkpoint': 'Vapi Checkpost',
                  'status': 'Cleared',
                },
                {
                  'id': 2,
                  'start_location': 'Punjab',
                  'end_location': 'Haryana',
                  'total_tax': 0,
                  'created_at': '2026-12-10',
                  'checkpoint': 'Ambala Checkpost',
                  'status': 'Cleared',
                },
                {
                  'id': 3,
                  'start_location': 'Rajasthan',
                  'end_location': 'Delhi',
                  'total_tax': null,
                  'created_at': '2026-12-08',
                  'checkpoint': 'Shahjahanpur Checkpost',
                  'status': 'Cleared',
                },
                {
                  'id': 4,
                  'start_location': 'Karnataka',
                  'end_location': 'Kerala',
                  'total_tax': 'N/A',
                  'created_at': '2026-12-07',
                  'checkpoint': 'Walayar Checkpost',
                  'status': 'Cleared',
                },
                {
                  'id': 5,
                  'start_location': 'Assam',
                  'end_location': 'West Bengal',
                  'total_tax': 1200,
                  'created_at': '2026-12-11',
                  'checkpoint': 'Boxirhat Checkpost',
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
        home: Scaffold(body: TransitHistoryScreen(vehicleNo: 'MH 01 AB 1234')),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('₹4000'), findsOneWidget);
    expect(find.text('₹2800'), findsOneWidget);
    expect(find.text('₹1200'), findsOneWidget);
    expect(find.text('₹0'), findsNWidgets(3));

    // Exercise tax sort dropdown to verify String/null/malformed sorting never throws.
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tax High').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'DashboardScreen renders without layout overflow at 320dp and 360dp phone widths',
      (WidgetTester tester) async {
    ApiService.setClientForTesting(
      MockClient((request) async {
        final path = request.url.path;
        if (path.contains('/compliance/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'compliance_status': 'invalid',
              'type': 'Heavy Multi-Axle Goods Carrier',
              'driver_name': 'Maheshwari Transport',
              'stats': {
                'monthly': 4200,
                'total_trips': 6,
                'history': [],
              },
            }),
            200,
          );
        }
        if (path.contains('/documents/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'documents': [
                {
                  'id': 1,
                  'name': 'Pollution Under Control (PUC)',
                  'status': 'valid',
                  'admin_status': 'approved',
                  'expiry': '2028-04-12',
                },
              ],
            }),
            200,
          );
        }
        if (path.contains('/tax-analytics/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'analytics': [
                {
                  'month': 'Dec',
                  'stateTax': 2800,
                  'tollCharges': 450,
                  'total': 3250,
                },
              ],
            }),
            200,
          );
        }
        if (path.contains('/trips/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'trips': [
                {
                  'start_location': 'Gujarat',
                  'end_location': 'Maharashtra',
                  'created_at': '2026-12-10',
                  'total_tax': '2800.00',
                },
              ],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 'success'}), 200);
      }),
    );

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final width in [320.0, 360.0]) {
      tester.view.physicalSize = Size(width, 780);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardScreen(
              vehicleNo: 'GJ 08 AS 5432',
              onNavigateTab: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.takeException(),
        isNull,
        reason: 'DashboardScreen overflowed at ${width}dp',
      );
      expect(find.text('Mandatory Compliance Matrix'), findsOneWidget);
      expect(find.text('Recent Transit Corridors'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
      'MainScaffold driver navigation has exact 5 website tabs without Wallet and opens each screen',
      (WidgetTester tester) async {
    ApiService.setDriverToken('driver-test-token');
    ApiService.setClientForTesting(
      MockClient((request) async {
        final path = request.url.path;
        if (path.contains('/compliance/')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'compliance_status': 'valid',
              'type': 'Heavy Wheeler',
              'driver_name': 'Ravi',
              'pass_token': 'driver.pass.token',
              'qr_ttl_seconds': 300,
              'stats': {'monthly': 0, 'total_trips': 0, 'history': []},
            }),
            200,
          );
        }
        if (path.contains('/documents/')) {
          return http.Response(
            jsonEncode({'status': 'success', 'documents': []}),
            200,
          );
        }
        if (path.contains('/tax-analytics/')) {
          return http.Response(
            jsonEncode({'status': 'success', 'analytics': []}),
            200,
          );
        }
        if (path.contains('/trips/')) {
          return http.Response(
            jsonEncode({'status': 'success', 'trips': []}),
            200,
          );
        }
        if (path.contains('/analyze-route')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'total_tax': 2800,
              'vehicle_type': 'Heavy Wheeler',
              'intermediate_states': [],
              'route': {
                'distance': '500 km',
                'duration': '8 hrs',
                'states': []
              },
              'tax_breakdown': [],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({'status': 'success', 'vehicles': []}),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MainScaffold(
          user: const {
            'id': 1,
            'name': 'Ravi',
            'role': 'DRIVER',
            'isAdmin': false,
            'activeVehicle': 'MH 01 AB 1234',
          },
          onLogout: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bottomNav =
        tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar));
    expect(bottomNav.items.length, 5);
    expect(
      bottomNav.items.map((item) => item.label).toList(),
      const ['Command', 'Route', 'Locker', 'Pass', 'Ledger'],
    );
    expect(find.text('Wallet'), findsNothing);

    await tester.tap(find.text('Route'));
    await tester.pumpAndSettle();
    expect(
        find.text('Interstate Corridor Route & Tax Planner'), findsOneWidget);

    await tester.tap(find.text('Locker'));
    await tester.pumpAndSettle();
    expect(find.text('Digital Document Locker'), findsOneWidget);

    await tester.tap(find.text('Pass'));
    await tester.pumpAndSettle();
    expect(find.text('Digital B-Pass & Verification'), findsOneWidget);
    expect(find.textContaining('Issue Fresh'), findsNothing);

    await tester.tap(find.text('Ledger'));
    await tester.pumpAndSettle();
    expect(find.text('Transit History Ledger'), findsOneWidget);

    await tester.tap(find.text('Command'));
    await tester.pumpAndSettle();
    expect(find.text('INTERSTATE CORRIDOR STATUS'), findsOneWidget);

    // Unmount MainScaffold cleanly so IndexedStack QRScannerScreen timer cancels before teardown.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'AdminDashboardScreen displays accurate counts, fleet approve/reject with reason, and separates expired status from accepted review',
      (WidgetTester tester) async {
    ApiService.setAdminToken('admin-test-token');
    final vehiclesList = <Map<String, dynamic>>[
      {
        'id': 1,
        'vehicle_no': 'MH 01 AB 1234',
        'type': 'Heavy Wheeler',
        'driver_name': 'Ravi Kumar',
        'driver_phone': '9876543210',
        'approval_status': 'pending',
        'rejection_reason': null,
        'doc_count': 2,
        'approved_doc_count': 1,
      },
      {
        'id': 2,
        'vehicle_no': 'GJ 08 AS 5432',
        'type': 'Medium Wheeler',
        'driver_name': 'Sita Devi',
        'driver_phone': '9123456780',
        'approval_status': 'rejected',
        'rejection_reason': 'RC chassis mismatch',
        'doc_count': 1,
        'approved_doc_count': 0,
      },
    ];
    final docsList = <Map<String, dynamic>>[
      {
        'id': 101,
        'vehicle_no': 'MH 01 AB 1234',
        'driver_name': 'Ravi Kumar',
        'name': 'Insurance Policy',
        'expiry': '2024-01-01',
        'status': 'expired',
        'admin_status': 'approved',
        'file_path': 'uploads/ins.pdf',
      },
      {
        'id': 102,
        'vehicle_no': 'MH 01 AB 1234',
        'driver_name': 'Ravi Kumar',
        'name': 'Vehicle RC',
        'expiry': '2030-05-01',
        'status': 'valid',
        'admin_status': 'pending',
        'file_path': 'uploads/rc.pdf',
      },
    ];

    ApiService.setClientForTesting(
      MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/admin/dashboard/stats')) {
          final pendingV = vehiclesList
              .where((v) => v['approval_status'] == 'pending')
              .length;
          final pendingD =
              docsList.where((d) => d['admin_status'] == 'pending').length;
          final expiredD =
              docsList.where((d) => d['status'] == 'expired').length;
          return http.Response(
            jsonEncode({
              'status': 'success',
              'stats': {
                'total_vehicles': vehiclesList.length,
                'pending_vehicle_approvals': pendingV,
                'pending_document_approvals': pendingD,
                'expired_documents': expiredD,
              },
              'recent_activities': [],
            }),
            200,
          );
        }
        if (path.endsWith('/admin/vehicles/all')) {
          return http.Response(
            jsonEncode({'status': 'success', 'vehicles': vehiclesList}),
            200,
          );
        }
        if (path.contains('/admin/vehicles/') && path.endsWith('/action')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final action = body['action']?.toString() ?? '';
          if (request.url.path.contains('MH') && action == 'reject') {
            vehiclesList[0]['approval_status'] = 'rejected';
            vehiclesList[0]['rejection_reason'] =
                body['remarks']?.toString() ?? 'Rejected';
          } else if (request.url.path.contains('GJ') && action == 'approve') {
            vehiclesList[1]['approval_status'] = 'approved';
            vehiclesList[1]['rejection_reason'] = null;
          }
          return http.Response(
            jsonEncode({'status': 'success', 'message': 'Updated'}),
            200,
          );
        }
        if (path.endsWith('/admin/documents')) {
          return http.Response(
            jsonEncode({'status': 'success', 'documents': docsList}),
            200,
          );
        }
        if (path.contains('/admin/documents/') && path.endsWith('/action')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['action'] == 'reject') {
            docsList[1]['admin_status'] = 'rejected';
            docsList[1]['rejection_reason'] = body['rejectionReason'];
          }
          return http.Response(
            jsonEncode({'status': 'success', 'message': 'Document updated'}),
            200,
          );
        }
        if (path.endsWith('/admin/tax-rates')) {
          return http.Response(
              jsonEncode({'status': 'success', 'rates': []}), 200);
        }
        if (path.endsWith('/admin/audit-logs')) {
          return http.Response(
              jsonEncode({'status': 'success', 'logs': []}), 200);
        }
        return http.Response('{}', 404);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          user: const {
            'name': 'Inspector Rao',
            'role': 'SUPER_ADMIN',
            'department': 'MoRTH',
          },
          onLogout: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total Fleet'), findsOneWidget);
    expect(find.text('Pending Vehicles'), findsOneWidget);
    expect(find.text('Pending Docs'), findsOneWidget);
    expect(find.text('Expired Docs'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    // Switch to Fleet tab -> verify existing rejected vehicle displays its rejection reason.
    await tester.tap(find.text('Fleet'));
    await tester.pumpAndSettle();
    expect(find.text('Rejection reason: RC chassis mismatch'), findsOneWidget);

    // Reject pending MH vehicle with custom reason.
    await tester.tap(find.text('Reject').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Permit expired');
    await tester.tap(find.text('Confirm Reject'));
    await tester.pumpAndSettle();

    expect(find.text('Rejection reason: Permit expired'), findsOneWidget);

    // Approve GJ vehicle and confirm status transitions cleanly to APPROVED.
    await tester.tap(find.text('Approve').last);
    await tester.pumpAndSettle();
    expect(find.text('Rejection reason: RC chassis mismatch'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('APPROVED'),
      ),
      findsOneWidget,
    );

    // Switch to Docs tab -> expired+accepted doc MUST show EXPIRED badge (not APPROVED).
    await tester.tap(find.text('Docs'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('EXPIRED'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('APPROVED'),
      ),
      findsNothing,
    );
    expect(find.textContaining('Review: Accepted'), findsOneWidget);

    // Reject pending RC document with reason and verify saved reason displays.
    await tester.tap(find.text('Reject').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Blurred RC hologram');
    await tester.tap(find.text('Confirm Reject'));
    await tester.pumpAndSettle();
    expect(find.text('Rejection reason: Blurred RC hologram'), findsOneWidget);
  });
}
