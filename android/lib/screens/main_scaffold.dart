import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';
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

  void _showDebugSheet() {
    if (kReleaseMode) return;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => const Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Developer API Diagnostic',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Only shown in debug builds. Release APKs always use HTTPS production.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            SizedBox(height: 12),
            DebugConnectionDiagnostic(),
          ],
        ),
      ),
    );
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
    final driverName = widget.user['name']?.toString() ?? 'Registered Driver';
    final userScope = widget.user['id'] != null
        ? 'driver:${widget.user['id']}'
        : 'vehicle:$activeVehicle';

    final screens = <Widget>[
      DashboardScreen(
        vehicleNo: activeVehicle,
        onNavigateTab: _switchTab,
        onSessionExpired: widget.onLogout,
      ),
      RoutePlannerScreen(
        vehicleNo: activeVehicle,
        onTripLogged: () => _switchTab(5),
      ),
      DocumentsScreen(
        vehicleNo: activeVehicle,
        userScope: userScope,
        onSessionExpired: widget.onLogout,
      ),
      WalletScreen(
        vehicleNo: activeVehicle,
        onSessionExpired: widget.onLogout,
      ),
      QRScannerScreen(
        vehicleNo: activeVehicle,
      ),
      TransitHistoryScreen(
        vehicleNo: activeVehicle,
        onNewDispatch: () => _switchTab(1),
        onSessionExpired: widget.onLogout,
      ),
    ];

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppTheme.primaryDark,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                LucideIcons.shield,
                color: Colors.white,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Row(
                children: [
                  const Text(
                    'BorderPass',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceSubtle,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.truck,
                            size: 12,
                            color: AppTheme.primary,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '$activeVehicle • $driverName',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'monospace',
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!kReleaseMode)
            IconButton(
              icon: const Icon(
                LucideIcons.terminal,
                size: 18,
                color: AppTheme.primary,
              ),
              tooltip: 'Debug API Diagnostic',
              onPressed: _showDebugSheet,
            ),
          IconButton(
            icon: const Icon(
              LucideIcons.logOut,
              size: 19,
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
          selectedFontSize: 10.5,
          unselectedFontSize: 10,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
          elevation: 0,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.layoutDashboard, size: 19),
              label: 'Command',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.navigation, size: 19),
              label: 'Route',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.fileCheck, size: 19),
              label: 'Locker',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.wallet, size: 19),
              label: 'Wallet',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.qrCode, size: 19),
              label: 'Pass',
            ),
            BottomNavigationBarItem(
              icon: Icon(LucideIcons.history, size: 19),
              label: 'Ledger',
            ),
          ],
        ),
      ),
    );
  }
}
