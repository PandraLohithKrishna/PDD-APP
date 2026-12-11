import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../config/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class BpStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final Color backgroundColor;
  final Color? borderColor;
  final IconData? icon;

  const BpStatusBadge({
    super.key,
    required this.label,
    required this.color,
    required this.backgroundColor,
    this.borderColor,
    this.icon,
  });

  factory BpStatusBadge.valid(String label, {IconData? icon}) => BpStatusBadge(
        label: label,
        color: AppTheme.statusGreen,
        backgroundColor: AppTheme.statusGreenBg,
        borderColor: const Color(0x4D0F9D91),
        icon: icon,
      );

  factory BpStatusBadge.expiring(String label, {IconData? icon}) =>
      BpStatusBadge(
        label: label,
        color: AppTheme.statusYellow,
        backgroundColor: AppTheme.statusYellowBg,
        borderColor: const Color(0x4DD97706),
        icon: icon,
      );

  factory BpStatusBadge.expired(String label, {IconData? icon}) =>
      BpStatusBadge(
        label: label,
        color: AppTheme.statusRed,
        backgroundColor: AppTheme.statusRedBg,
        borderColor: const Color(0x4DDC2626),
        icon: icon,
      );

  factory BpStatusBadge.pending(String label, {IconData? icon}) =>
      BpStatusBadge(
        label: label,
        color: AppTheme.statusPending,
        backgroundColor: AppTheme.statusPendingBg,
        borderColor: const Color(0xFFCBD5E1),
        icon: icon,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor ?? color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.35,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BpErrorCard extends StatelessWidget {
  final Map<String, dynamic>? response;
  final String fallbackMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onSignOut;

  const BpErrorCard({
    super.key,
    required this.response,
    required this.fallbackMessage,
    this.onRetry,
    this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final bool isConnection =
        response?['offline'] == true || response?['errorType'] == 'connection';
    final bool isAuth =
        response?['unauthorized'] == true || response?['errorType'] == 'auth';

    final String title = isConnection
        ? 'Backend Connection Unavailable'
        : isAuth
            ? 'Session Expired or Unauthorized'
            : 'Server Request Error';
    final String msg = response?['message']?.toString() ?? fallbackMessage;
    final IconData icon = isConnection
        ? LucideIcons.wifiOff
        : isAuth
            ? LucideIcons.lock
            : LucideIcons.alertTriangle;
    final Color accent =
        isConnection ? AppTheme.statusYellow : AppTheme.statusRed;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 28, color: accent),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                msg,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (onRetry != null)
                    ElevatedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(LucideIcons.refreshCw, size: 15),
                      label: const Text('Retry'),
                    ),
                  if (isAuth && onSignOut != null)
                    OutlinedButton.icon(
                      onPressed: onSignOut,
                      icon: const Icon(LucideIcons.logOut, size: 15),
                      label: const Text('Sign In Again'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Debug-only connectivity diagnostic panel for Android Studio / USB verification.
/// Never displays anything when `kReleaseMode` is true.
class DebugConnectionDiagnostic extends StatefulWidget {
  final bool darkSurface;

  const DebugConnectionDiagnostic({
    super.key,
    this.darkSurface = false,
  });

  @override
  State<DebugConnectionDiagnostic> createState() =>
      _DebugConnectionDiagnosticState();
}

class _DebugConnectionDiagnosticState extends State<DebugConnectionDiagnostic> {
  bool checking = false;
  Map<String, dynamic>? lastHealth;

  Future<void> _runCheck() async {
    setState(() => checking = true);
    final res = await ApiService.checkBackendHealth();
    if (!mounted) return;
    setState(() {
      lastHealth = res;
      checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (kReleaseMode) {
      return const SizedBox.shrink();
    }

    final bool reachable = lastHealth?['reachable'] == true;
    final Color bg =
        widget.darkSurface ? const Color(0xFF101827) : AppTheme.surfaceSubtle;
    final Color border =
        widget.darkSurface ? const Color(0x26E5E9F0) : AppTheme.borderColor;
    final Color fg =
        widget.darkSurface ? const Color(0xFFF8FAFC) : AppTheme.textPrimary;
    final Color sub =
        widget.darkSurface ? const Color(0xFF94A3B8) : AppTheme.textSecondary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                lastHealth == null
                    ? LucideIcons.terminal
                    : (reachable
                        ? LucideIcons.checkCircle2
                        : LucideIcons.wifiOff),
                size: 14,
                color: lastHealth == null
                    ? AppTheme.primaryLight
                    : (reachable ? AppTheme.statusGreen : AppTheme.statusRed),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'DEBUG API: ${ApiConfig.modeLabel}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
              TextButton(
                onPressed: checking ? null : _runCheck,
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  checking ? 'Checking...' : 'Check Server',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            ApiConfig.baseUrl,
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: sub,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Precedence: API_ENV=local > API_BASE_URL > API_ENV > default',
            style: TextStyle(
              fontSize: 10,
              color: sub,
            ),
          ),
          if (ApiConfig.hasIgnoredExplicitOverride) ...[
            const SizedBox(height: 4),
            const Text(
              'Note: Explicit API_BASE_URL was ignored because API_ENV=local is active.',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.warmAccent,
              ),
            ),
          ],
          if (lastHealth != null) ...[
            const SizedBox(height: 4),
            Text(
              lastHealth!['message']?.toString() ?? '',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: reachable ? AppTheme.statusGreen : AppTheme.statusRed,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
