import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import 'auth_screen.dart';
import 'dashboard_screen.dart';
import 'documents_screen.dart';
import 'route_planner_screen.dart';
import 'qr_scanner_screen.dart';
import '../services/api_service.dart';
class MainScaffold extends StatefulWidget {
  final Map<String, dynamic> user;

  const MainScaffold({Key? key, required this.user}) : super(key: key);

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  late String _activeVehicle;

  @override
  void initState() {
    super.initState();
    _activeVehicle = widget.user['activeVehicle'] ?? 'NO_VEHICLE';
  }


  void _onLogout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user');
    await prefs.remove('activeVehicle');
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AuthScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      DashboardScreen(activeVehicle: _activeVehicle),
      RoutePlannerScreen(activeVehicle: _activeVehicle),
      DocumentsScreen(activeVehicle: _activeVehicle),
      QRScannerScreen(activeVehicle: _activeVehicle),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(8)
              ),
              child: const Icon(LucideIcons.shieldCheck, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            const Text('B-Pass', style: TextStyle(color: AppTheme.primaryDark, fontWeight: FontWeight.w900)),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderColor)
            ),
            child: Row(
              children: [
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(widget.user['name'] ?? 'Driver', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    Text(_activeVehicle, style: const TextStyle(color: AppTheme.primary, fontSize: 10, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _onLogout,
                  child: const CircleAvatar(
                    radius: 14,
                    backgroundColor: AppTheme.primary,
                    child: Icon(LucideIcons.logOut, size: 14, color: Colors.white),
                  ),
                )
              ],
            ),
          )
        ],
      ),
      body: pages[_currentIndex],
      bottomNavigationBar: Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 5))
          ],
          border: Border.all(color: AppTheme.borderColor)
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (i) => setState(() => _currentIndex = i),
            type: BottomNavigationBarType.fixed,
            backgroundColor: Colors.white,
            selectedItemColor: AppTheme.primary,
            unselectedItemColor: AppTheme.textTertiary,
            showSelectedLabels: true,
            showUnselectedLabels: true,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10),
            unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10),
            items: const [
              BottomNavigationBarItem(icon: Icon(LucideIcons.layoutDashboard), label: 'Home'),
              BottomNavigationBarItem(icon: Icon(LucideIcons.navigation), label: 'Route'),
              BottomNavigationBarItem(icon: Icon(LucideIcons.fileText), label: 'Documents'),
              BottomNavigationBarItem(icon: Icon(LucideIcons.qrCode), label: 'Verify'),
            ],
          ),
        ),
      ),
    );
  }
}
