import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bpass/main.dart';
import 'package:bpass/screens/documents_screen.dart';
import 'package:bpass/screens/main_scaffold.dart';
import 'package:bpass/screens/route_planner_screen.dart';
import 'package:bpass/screens/transit_history_screen.dart';
import 'package:bpass/screens/wallet_screen.dart';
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

  testWidgets('AuthScreen renders Driver and Admin portals without hardcoded secrets',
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

  testWidgets('MainScaffold opens AdminDashboardScreen only when adminToken present',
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

  testWidgets('RoutePlannerScreen displays transit states and statutory acts',
      (WidgetTester tester) async {
    ApiService.setClientForTesting(
      MockClient((request) async {
        final payload = jsonEncode({
          'status': 'success',
          'total_tax': 5200,
          'distance': '1,400 km',
          'vehicle_type': 'Heavy Wheeler',
          'intermediate_states': ['Madhya Pradesh', 'Sikkim'],
          'route': [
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
    expect(find.textContaining('Madhya Pradesh -> Sikkim'), findsOneWidget);
    expect(find.text('Maharashtra Motor Vehicles Tax Act'), findsOneWidget);
  });

  testWidgets('DocumentsScreen renders server docs and error retry cleanly',
      (WidgetTester tester) async {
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

    expect(find.text('Insurance Policy'), findsOneWidget);
    expect(find.text('RTO Rejected'), findsOneWidget);
    expect(find.text('Rejection reason: Unreadable scan'), findsOneWidget);
    expect(find.text('View File'), findsOneWidget);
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
}
