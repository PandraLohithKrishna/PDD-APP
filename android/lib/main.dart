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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BPassApp());
}

class BPassApp extends StatefulWidget {
  final Map<String, dynamic>? initialUser;
  final bool autoRestoreSession;

  const BPassApp({
    super.key,
    this.initialUser,
    this.autoRestoreSession = true,
  });

  @override
  State<BPassApp> createState() => _BPassAppState();
}

class _BPassAppState extends State<BPassApp> {
  Map<String, dynamic>? _user;
  bool _initializing = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialUser != null) {
      _user = widget.initialUser;
      _initializing = false;
    } else if (widget.autoRestoreSession) {
      _restoreSession();
    } else {
      _initializing = false;
    }
  }

  Future<void> _restoreSession() async {
    try {
      final restored = await restoreServerSession();
      if (mounted) {
        setState(() {
          _user = restored;
          _initializing = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _user = null;
          _initializing = false;
        });
      }
    }
  }

  void _handleLoginSuccess(Map<String, dynamic> userData) {
    setState(() {
      _user = userData;
      _initializing = false;
    });
  }

  Future<void> _handleLogout() async {
    await ApiService.logout();
    if (!mounted) return;
    setState(() {
      _user = null;
      _initializing = false;
    });
  }

  Widget _buildSplash() {
    return Scaffold(
      backgroundColor: AppTheme.darkSurface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.directions_transit,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'BorderPass',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Unified Transit Clearance',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 28),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                color: AppTheme.primary,
                strokeWidth: 2.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String currentKey = _initializing
        ? 'splash'
        : (_user == null
            ? 'auth'
            : 'main_${_user!['id'] ?? _user!['activeVehicle']}');

    return MaterialApp(
      title: 'BorderPass',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: KeyedSubtree(
        key: ValueKey(currentKey),
        child: _initializing
            ? _buildSplash()
            : (_user == null
                ? AuthScreen(onLoginSuccess: _handleLoginSuccess)
                : MainScaffold(user: _user!, onLogout: _handleLogout)),
      ),
    );
  }
}
