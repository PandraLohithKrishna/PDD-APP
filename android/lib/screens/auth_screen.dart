import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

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
      return 'Password must be at least 8 characters.';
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
        errorMessage = 'Enter a valid 10-digit mobile number.';
        infoMessage = null;
      });
      return;
    }

    if (password.isEmpty) {
      setState(() {
        errorMessage = 'Password is required.';
        infoMessage = null;
      });
      return;
    }

    if (!isLogin) {
      if (name.isEmpty || vehicle.isEmpty) {
        setState(() {
          errorMessage =
              'Driver name and vehicle registration number are required.';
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
        errorMessage = 'Admin username and password are required.';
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
            'Invalid administrator credentials.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: isAdminPortal ? AppTheme.slate800 : AppTheme.primary,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: (isAdminPortal
                                ? AppTheme.slate800
                                : AppTheme.primary)
                            .withOpacity(0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      )
                    ],
                  ),
                  child: Icon(
                    isAdminPortal ? LucideIcons.shieldCheck : LucideIcons.shield,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'BorderPass',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Unified Transit Clearance',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 24),

              // Portal Role Switcher (Driver vs RTO Admin)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppTheme.slate100,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _portalTab(
                        label: 'Driver Portal',
                        icon: LucideIcons.truck,
                        selected: !isAdminPortal,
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
                        icon: LucideIcons.lock,
                        selected: isAdminPortal,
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
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppTheme.borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: isAdminPortal ? _buildAdminCard() : _buildDriverCard(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _portalTab({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? AppTheme.primary : AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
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
        Text(
          isLogin ? 'Driver Sign In' : 'Register Fleet Vehicle',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          isLogin
              ? 'Sign in with your 10-digit mobile number and password'
              : 'Create a password-protected driver profile and register your vehicle',
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 18),
        if (!isLogin) ...[
          _buildInput('Driver Full Name', _nameCtrl, LucideIcons.user),
          const SizedBox(height: 14),
        ],
        _buildInput(
          '10-Digit Mobile Number',
          _phoneCtrl,
          LucideIcons.phone,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _driverPassCtrl,
          obscureText: obscureDriverPassword,
          decoration: InputDecoration(
            labelText: isLogin
                ? 'Password'
                : 'Password (8+ chars, letters & numbers)',
            prefixIcon: const Icon(LucideIcons.keyRound, size: 18),
            suffixIcon: IconButton(
              icon: Icon(
                obscureDriverPassword ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 18,
              ),
              onPressed: () => setState(
                () => obscureDriverPassword = !obscureDriverPassword,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppTheme.borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppTheme.borderColor),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
        if (!isLogin) ...[
          const SizedBox(height: 14),
          TextField(
            controller: _confirmPassCtrl,
            obscureText: obscureDriverPassword,
            decoration: InputDecoration(
              labelText: 'Confirm Password',
              prefixIcon: const Icon(LucideIcons.shieldCheck, size: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppTheme.borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppTheme.borderColor),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        _buildInput(
          isLogin
              ? 'Vehicle Number (optional if single vehicle)'
              : 'Vehicle Plate (e.g. MH 01 AB 1234)',
          _vehicleCtrl,
          LucideIcons.truck,
          textCapitalization: TextCapitalization.characters,
        ),
        if (!isLogin) ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: _truckType,
            decoration: InputDecoration(
              labelText: 'Vehicle Category',
              prefixIcon: const Icon(LucideIcons.layers, size: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
            items: _vehicleCategories
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _truckType = v);
            },
          ),
        ],
        if (errorMessage != null) ...[
          const SizedBox(height: 14),
          _buildErrorBanner(errorMessage!),
        ],
        if (infoMessage != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.indigo50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary.withOpacity(0.25)),
            ),
            child: Text(
              infoMessage!,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12),
            ),
          ),
        ],
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: loading ? null : _submitDriver,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 0,
          ),
          child: loading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  isLogin
                      ? 'Continue to Command Center'
                      : 'Register & Continue',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
        if (isLogin) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: loading ? null : _handleResetInfo,
            child: const Text(
              'Forgot password or legacy phone account?',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => setState(() {
            isLogin = !isLogin;
            errorMessage = null;
            infoMessage = null;
          }),
          child: Text(
            isLogin
                ? 'New driver or fleet? Register vehicle'
                : 'Already registered? Sign in instead',
            style: const TextStyle(
              color: AppTheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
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
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Restricted regulatory console verified via backend session tokens',
          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 18),
        _buildInput('Admin Username', _adminUserCtrl, LucideIcons.userCheck),
        const SizedBox(height: 14),
        TextField(
          controller: _adminPassCtrl,
          obscureText: obscureAdminPassword,
          decoration: InputDecoration(
            labelText: 'Administrator Password',
            prefixIcon: const Icon(LucideIcons.keyRound, size: 18),
            suffixIcon: IconButton(
              icon: Icon(
                obscureAdminPassword ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 18,
              ),
              onPressed: () => setState(
                () => obscureAdminPassword = !obscureAdminPassword,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppTheme.borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppTheme.borderColor),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 14),
          _buildErrorBanner(errorMessage!),
        ],
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: loading ? null : _submitAdmin,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.slate800,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 0,
          ),
          child: loading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Text(
                  'Authenticate Officer Session',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(String msg) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Text(
        msg,
        style: const TextStyle(color: AppTheme.statusRed, fontSize: 12),
      ),
    );
  }

  Widget _buildInput(
    String label,
    TextEditingController ctrl,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppTheme.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppTheme.borderColor),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
    );
  }
}
