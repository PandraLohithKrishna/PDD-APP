import 'package:flutter/material.dart';
import 'screens/auth_screen.dart';
import 'screens/main_scaffold.dart';
import 'services/api_service.dart';
import 'services/secure_vault.dart';
import 'theme/app_theme.dart';

/// Restores a session ONLY by verifying the keystore-stored token with the backend.
/// Never trusts client-saved role/admin flags without server verification.
Future<Map<String, dynamic>?> restoreServerSession() async {
  final savedToken = await SecureVault.readAuthToken();
  if (savedToken == null || savedToken.trim().isEmpty) {
    return null;
  }

  // Temporarily attach token solely to validate it via GET /api/auth/me.
  ApiService.setDriverToken(savedToken);
  final me = await ApiService.getSessionMe();
  if (me['status'] == 'success' && me['session'] is Map) {
    final session = Map<String, dynamic>.from(me['session'] as Map);
    final role = session['role']?.toString().toUpperCase() ?? '';
    final isAdmin =
        session['isAdmin'] == true || role == 'ADMIN' || role == 'SUPER_ADMIN';
    if (isAdmin) {
      ApiService.clearAllTokens();
      ApiService.setAdminToken(savedToken);
    } else {
      ApiService.clearAdminToken();
      ApiService.setDriverToken(savedToken);
    }
    return session;
  }

  ApiService.clearAllTokens();
  await SecureVault.clearSessionAndFiles();
  return null;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initialUser = await restoreServerSession();
  runApp(BPassApp(initialUser: initialUser));
}

class BPassApp extends StatefulWidget {
  final Map<String, dynamic>? initialUser;
  const BPassApp({super.key, this.initialUser});

  @override
  State<BPassApp> createState() => _BPassAppState();
}

class _BPassAppState extends State<BPassApp> {
  Map<String, dynamic>? _user;

  @override
  void initState() {
    super.initState();
    _user = widget.initialUser;
  }

  void _handleLoginSuccess(Map<String, dynamic> userData) {
    setState(() {
      _user = userData;
    });
  }

  Future<void> _handleLogout() async {
    await ApiService.logout();
    if (!mounted) return;
    setState(() {
      _user = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BorderPass',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: _user == null
          ? AuthScreen(onLoginSuccess: _handleLoginSuccess)
          : MainScaffold(user: _user!, onLogout: _handleLogout),
    );
  }
}
