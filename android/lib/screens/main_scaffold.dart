import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'admin_dashboard_screen.dart';
import 'dashboard_screen.dart';
import 'documents_screen.dart';
import 'qr_scanner_screen.dart';
import 'route_planner_screen.dart';
import 'transit_history_screen.dart';
import 'wallet_screen.dart';

class MainScaffold extends StatefulWidget {
  final Map<String, dynamic> user;
  final VoidCallback onLogout;

  const MainScaffold({
    super.key,
    required this.user,
    required this.onLogout,
  });

  static bool hasAdminClaim(Map<String, dynamic> user) {
    final role = user['role']?.toString().toUpperCase() ?? '';
    return user['isAdmin'] == true || role == 'ADMIN' || role == 'SUPER_ADMIN';
  }

  static bool isAuthorizedAdmin(Map<String, dynamic> user) {
    return hasAdminClaim(user) && ApiService.adminToken != null;
  }

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;

  void _switchTab(int index) {
    if (index >= 0 && index < 6) {
      setState(() => _currentIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MainScaffold.hasAdminClaim(widget.user)) {
      if (!MainScaffold.isAuthorizedAdmin(widget.user)) {
        return Scaffold(
          backgroundColor: AppTheme.background,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.shieldAlert,
                    size: 42,
                    color: AppTheme.statusRed,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Administrator Session Required',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'No active backend admin token is loaded. Sign in again to verify credentials.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: widget.onLogout,
                    child: const Text('Return to Sign In'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return AdminDashboardScreen(
        user: widget.user,
        onLogout: widget.onLogout,
      );
    }

    final activeVehicle =
        (widget.user['activeVehicle']?.toString().trim().isNotEmpty ?? false)
            ? widget.user['activeVehicle'].toString().trim().toUpperCase()
            : 'NO_VEHICLE';
    final driverName = widget.user['name']?.toString() ?? 'Driver';
    final userScope = widget.user['id'] != null
        ? 'driver:${widget.user['id']}'
        : 'vehicle:$activeVehicle';

    final screens = <Widget>[
      DashboardScreen(
        vehicleNo: activeVehicle,
        onNavigateTab: _switchTab,
      ),
      RoutePlannerScreen(vehicleNo: activeVehicle),
      DocumentsScreen(vehicleNo: activeVehicle, userScope: userScope),
      WalletScreen(vehicleNo: activeVehicle),
      QRScannerScreen(vehicleNo: activeVehicle),
      TransitHistoryScreen(vehicleNo: activeVehicle),
    ];

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                LucideIcons.shield,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'BorderPass',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    '$activeVehicle • $driverName',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(
              LucideIcons.logOut,
              size: 20,
              color: AppTheme.textSecondary,
            ),
            tooltip: 'Sign Out',
            onPressed: widget.onLogout,
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppTheme.borderColor, height: 1),
        ),
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppTheme.borderColor, width: 1),
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (idx) => setState(() => _currentIndex = idx),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppTheme.primary,
          unselectedItemColor: AppTheme.textSecondary,
          selectedFontSize: 10,
          unselectedFontSize: 10,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
          elevation: 0,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.layoutDashboard, size: 20),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.map, size: 20),
              label: 'Route',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.fileText, size: 20),
              label: 'Docs',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.wallet, size: 20),
              label: 'Wallet',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.qrCode, size: 20),
              label: 'Verify',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.history, size: 20),
              label: 'History',
            ),
          ],
        ),
      ),
    );
  }
}
