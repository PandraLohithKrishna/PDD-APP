import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';

class AuthScreen extends StatefulWidget {
  final void Function(Map<String, dynamic>) onLoginSuccess;

  const AuthScreen({super.key, required this.onLoginSuccess});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const List<String> _vehicleCategories = [
    'Heavy Wheeler',
    'Medium Wheeler',
    'Light Wheeler',
  ];

  bool isAdminPortal = false;
  bool isLogin = true;
  bool loading = false;
  bool obscureDriverPassword = true;
  bool obscureAdminPassword = true;
  String? errorMessage;
  String? infoMessage;

  // Driver fields (never prefilled with demo credentials)
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _driverPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  final _vehicleCtrl = TextEditingController();
  String _truckType = 'Heavy Wheeler';

  // Admin fields (never prefilled with hardcoded credentials)
  final _adminUserCtrl = TextEditingController();
  final _adminPassCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _driverPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    _vehicleCtrl.dispose();
    _adminUserCtrl.dispose();
    _adminPassCtrl.dispose();
    super.dispose();
  }

  String? _validateDriverPassword(String pw) {
    if (pw.length < 8) {
      return 'Password must be at least 8 characters with letters and numbers.';
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(pw) || !RegExp(r'[0-9]').hasMatch(pw)) {
      return 'Password must contain at least one letter and one number.';
    }
    return null;
  }

  Future<void> _submitDriver() async {
    final phoneDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final password = _driverPassCtrl.text;
    final vehicle = _vehicleCtrl.text.trim().toUpperCase();
    final name = _nameCtrl.text.trim();

    if (phoneDigits.length != 10) {
      setState(() {
        errorMessage = 'Please enter a valid 10-digit mobile number.';
        infoMessage = null;
      });
      return;
    }

    if (password.isEmpty) {
      setState(() {
        errorMessage = 'Password is required to sign in.';
        infoMessage = null;
      });
      return;
    }

    if (!isLogin) {
      if (name.isEmpty || vehicle.isEmpty) {
        setState(() {
          errorMessage =
              'Driver name and commercial vehicle plate number are required.';
          infoMessage = null;
        });
        return;
      }
      final pwErr = _validateDriverPassword(password);
      if (pwErr != null) {
        setState(() {
          errorMessage = pwErr;
          infoMessage = null;
        });
        return;
      }
      if (password != _confirmPassCtrl.text) {
        setState(() {
          errorMessage = 'Passwords do not match.';
          infoMessage = null;
        });
        return;
      }
    }

    setState(() {
      loading = true;
      errorMessage = null;
      infoMessage = null;
    });

    final res = isLogin
        ? await ApiService.apiLogin(
            phoneDigits,
            password,
            vehicleNo: vehicle,
          )
        : await ApiService.apiSignup(
            name: name,
            phone: phoneDigits,
            password: password,
            vehicleNo: vehicle,
            truckType: _truckType,
          );

    if (!mounted) return;
    setState(() => loading = false);

    if (res['status'] == 'success' && res['user'] is Map) {
      final rawUser = Map<String, dynamic>.from(res['user'] as Map);
      final safeSession = <String, dynamic>{
        'id': rawUser['id'],
        'name': rawUser['name']?.toString() ?? name,
        'activeVehicle':
            (rawUser['activeVehicle'] ?? vehicle).toString().toUpperCase(),
        'role': 'driver',
        'isAdmin': false,
      };
      _driverPassCtrl.clear();
      _confirmPassCtrl.clear();
      if (!mounted) return;
      widget.onLoginSuccess(safeSession);
    } else {
      setState(() {
        errorMessage = res['message']?.toString() ??
            res['error']?.toString() ??
            'Authentication failed.';
      });
    }
  }

  Future<void> _handleResetInfo() async {
    setState(() {
      loading = true;
      errorMessage = null;
      infoMessage = null;
    });
    final res = await ApiService.requestPasswordReset(_phoneCtrl.text.trim());
    if (!mounted) return;
    setState(() {
      loading = false;
      infoMessage = res['message']?.toString() ??
          res['error']?.toString() ??
          'Self-service password reset requires an SMS/OTP provider. Contact your fleet or RTO administrator for verified password enrollment.';
    });
  }

  Future<void> _submitAdmin() async {
    final username = _adminUserCtrl.text.trim();
    final password = _adminPassCtrl.text;

    if (username.isEmpty || password.isEmpty) {
      setState(() {
        errorMessage = 'Admin username and clearance password are required.';
        infoMessage = null;
      });
      return;
    }

    setState(() {
      loading = true;
      errorMessage = null;
      infoMessage = null;
    });

    final res = await ApiService.adminLogin(
      username: username,
      password: password,
    );

    if (!mounted) return;
    setState(() => loading = false);

    if (res['status'] == 'success' &&
        res['admin'] is Map &&
        res['token'] != null) {
      final rawAdmin = Map<String, dynamic>.from(res['admin'] as Map);
      final adminSession = <String, dynamic>{
        'id': rawAdmin['id'],
        'username': rawAdmin['username']?.toString() ?? username,
        'name': rawAdmin['name']?.toString() ?? 'RTO Officer',
        'department':
            rawAdmin['department']?.toString() ?? 'Transport Authority',
        'role': rawAdmin['role']?.toString() ?? 'SUPER_ADMIN',
        'isAdmin': true,
      };
      _adminPassCtrl.clear();
      if (!mounted) return;
      widget.onLoginSuccess(adminSession);
    } else {
      setState(() {
        errorMessage = res['message']?.toString() ??
            res['error']?.toString() ??
            'Invalid administrator clearance credentials.';
      });
    }
  }

  InputDecoration _darkInputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppTheme.primaryDark,
      labelStyle: const TextStyle(
        color: Color(0xFF94A3B8),
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
      prefixIcon: Icon(icon, size: 17, color: const Color(0xFF64748B)),
      suffixIcon: suffixIcon,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0x26E5E9F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: isAdminPortal ? AppTheme.warmAccent : AppTheme.primary,
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.15,
            colors: [AppTheme.darkSurface, AppTheme.primaryDark],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A2333),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0x1FE5E9F0)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 28,
                            offset: Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Brand Header matching website/src/pages/Auth.jsx
                          Center(
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: isAdminPortal
                                    ? AppTheme.warmAccent
                                    : AppTheme.primary,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                isAdminPortal
                                    ? LucideIcons.shieldCheck
                                    : LucideIcons.truck,
                                color: isAdminPortal
                                    ? AppTheme.primaryDark
                                    : Colors.white,
                                size: 26,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'BorderPass',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Unified Transit Clearance',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Unified Role Selector (Driver vs RTO Admin)
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryDark.withOpacity(0.85),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0x1FE5E9F0),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _portalTab(
                                    label: 'Driver Portal',
                                    icon: LucideIcons.truck,
                                    selected: !isAdminPortal,
                                    activeBg: AppTheme.primary,
                                    activeFg: Colors.white,
                                    onTap: () => setState(() {
                                      isAdminPortal = false;
                                      errorMessage = null;
                                      infoMessage = null;
                                    }),
                                  ),
                                ),
                                Expanded(
                                  child: _portalTab(
                                    label: 'RTO Admin',
                                    icon: LucideIcons.shield,
                                    selected: isAdminPortal,
                                    activeBg: AppTheme.warmAccent,
                                    activeFg: AppTheme.primaryDark,
                                    onTap: () => setState(() {
                                      isAdminPortal = true;
                                      errorMessage = null;
                                      infoMessage = null;
                                    }),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          if (isAdminPortal)
                            _buildAdminCard()
                          else
                            _buildDriverCard(),
                        ],
                      ),
                    ),
                    if (!kReleaseMode) ...[
                      const SizedBox(height: 16),
                      const DebugConnectionDiagnostic(darkSurface: true),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _portalTab({
    required String label,
    required IconData icon,
    required bool selected,
    required Color activeBg,
    required Color activeFg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? activeFg : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? activeFg : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDriverCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sub-mode tabs matching Auth.jsx ("Sign In Existing Driver" | "Register New Vehicle")
        Container(
          padding: const EdgeInsets.only(bottom: 10),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Color(0x1FE5E9F0)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() {
                    isLogin = true;
                    errorMessage = null;
                    infoMessage = null;
                  }),
                  child: Text(
                    'Sign In Existing Driver',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isLogin ? FontWeight.w800 : FontWeight.w600,
                      color: isLogin
                          ? AppTheme.primaryLight
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() {
                    isLogin = false;
                    errorMessage = null;
                    infoMessage = null;
                  }),
                  child: Text(
                    'Register New Vehicle',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: !isLogin ? FontWeight.w800 : FontWeight.w600,
                      color: !isLogin
                          ? AppTheme.primaryLight
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (!isLogin) ...[
          TextField(
            controller: _nameCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: _darkInputDecoration(
              label: 'Driver Full Name *',
              hint: 'e.g. Ramesh Singh',
              icon: LucideIcons.user,
            ),
          ),
          const SizedBox(height: 12),
        ],

        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _darkInputDecoration(
            label: 'Registered Mobile Number *',
            hint: '10-digit mobile number',
            icon: LucideIcons.phone,
          ),
        ),
        const SizedBox(height: 12),

        TextField(
          controller: _vehicleCtrl,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontFamily: 'monospace',
            fontWeight: FontWeight.w800,
          ),
          decoration: _darkInputDecoration(
            label: isLogin
                ? 'Commercial Vehicle Plate (optional if 1 vehicle)'
                : 'Commercial Vehicle Plate Number *',
            hint: 'e.g. MH 01 AB 1234',
            icon: LucideIcons.truck,
          ),
        ),

        if (!isLogin) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _truckType,
            dropdownColor: const Color(0xFF1A2333),
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: _darkInputDecoration(
              label: 'Vehicle Classification *',
              hint: 'Select vehicle class',
              icon: LucideIcons.layers,
            ),
            items: _vehicleCategories
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _truckType = v);
            },
          ),
        ],
        const SizedBox(height: 12),

        TextField(
          controller: _driverPassCtrl,
          obscureText: obscureDriverPassword,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _darkInputDecoration(
            label: isLogin
                ? 'Security Password *'
                : 'Security Password (8+ chars, letters & numbers) *',
            hint: 'Account password',
            icon: LucideIcons.lock,
            suffixIcon: IconButton(
              icon: Icon(
                obscureDriverPassword ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 17,
                color: const Color(0xFF94A3B8),
              ),
              onPressed: () => setState(
                () => obscureDriverPassword = !obscureDriverPassword,
              ),
            ),
          ),
        ),

        if (!isLogin) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _confirmPassCtrl,
            obscureText: obscureDriverPassword,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: _darkInputDecoration(
              label: 'Confirm Password *',
              hint: 'Re-enter password',
              icon: LucideIcons.shieldCheck,
            ),
          ),
        ],

        if (errorMessage != null) ...[
          const SizedBox(height: 12),
          _buildDarkFeedbackBanner(errorMessage!, isError: true),
        ],
        if (infoMessage != null) ...[
          const SizedBox(height: 12),
          _buildDarkFeedbackBanner(infoMessage!, isError: false),
        ],

        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: loading ? null : _submitDriver,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: loading
              ? const SizedBox(
                  height: 17,
                  width: 17,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Icon(LucideIcons.arrowRight, size: 17),
          label: Text(
            loading
                ? 'Authenticating...'
                : (isLogin
                    ? 'Sign In to Driver Fleet'
                    : 'Register & Enter Fleet'),
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
        ),

        if (isLogin) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: loading ? null : _handleResetInfo,
            child: const Text(
              'Forgot password or legacy phone account?',
              style: TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAdminCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'RTO Officer Sign In',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Authorized surveillance console verified via backend session tokens',
          style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _adminUserCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _darkInputDecoration(
            label: 'RTO Authority ID / Username *',
            hint: 'e.g. admin',
            icon: LucideIcons.building2,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _adminPassCtrl,
          obscureText: obscureAdminPassword,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: _darkInputDecoration(
            label: 'Clearance Password *',
            hint: 'Enter security password',
            icon: LucideIcons.keyRound,
            suffixIcon: IconButton(
              icon: Icon(
                obscureAdminPassword ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 17,
                color: const Color(0xFF94A3B8),
              ),
              onPressed: () => setState(
                () => obscureAdminPassword = !obscureAdminPassword,
              ),
            ),
          ),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 12),
          _buildDarkFeedbackBanner(errorMessage!, isError: true),
        ],
        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: loading ? null : _submitAdmin,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.warmAccent,
            foregroundColor: AppTheme.primaryDark,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: loading
              ? const SizedBox(
                  height: 17,
                  width: 17,
                  child: CircularProgressIndicator(
                    color: AppTheme.primaryDark,
                    strokeWidth: 2,
                  ),
                )
              : const Icon(LucideIcons.arrowRight, size: 17),
          label: Text(
            loading ? 'Authenticating...' : 'Authenticate Admin Authority',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _buildDarkFeedbackBanner(String msg, {required bool isError}) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: isError
            ? const Color(0x26EF4444)
            : AppTheme.primary.withOpacity(0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isError
              ? const Color(0x66EF4444)
              : AppTheme.primaryLight.withOpacity(0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? LucideIcons.alertCircle : LucideIcons.info,
            size: 16,
            color: isError ? const Color(0xFFFCA5A5) : AppTheme.primaryLight,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              msg,
              style: TextStyle(
                color: isError ? const Color(0xFFFCA5A5) : Colors.white,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
