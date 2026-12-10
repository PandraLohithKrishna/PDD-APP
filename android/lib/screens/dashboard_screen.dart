import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class DashboardScreen extends StatefulWidget {
  final String vehicleNo;
  final void Function(int tabIndex)? onNavigateTab;

  const DashboardScreen({
    super.key,
    required this.vehicleNo,
    this.onNavigateTab,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool loading = true;
  bool isOffline = false;
  String? errorMessage;
  Map<String, dynamic>? compliance;
  List<Map<String, dynamic>> taxAnalytics = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() {
      loading = true;
      errorMessage = null;
      isOffline = false;
    });

    final results = await Future.wait([
      ApiService.getCompliance(widget.vehicleNo),
      ApiService.getTaxAnalytics(widget.vehicleNo),
    ]);

    if (!mounted) return;
    final compRes = results[0];
    final analyticsRes = results[1];

    if (compRes['status'] == 'success') {
      final rawAnalytics = analyticsRes['analytics'];
      final List<Map<String, dynamic>> parsedAnalytics = rawAnalytics is List
          ? rawAnalytics
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : [];

      setState(() {
        compliance = compRes;
        taxAnalytics = parsedAnalytics;
        loading = false;
      });
    } else {
      setState(() {
        compliance = null;
        isOffline = compRes['offline'] == true;
        errorMessage = compRes['message']?.toString() ??
            'Failed to load compliance dashboard.';
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppTheme.primary),
            SizedBox(height: 12),
            Text(
              'Loading command center metrics...',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (errorMessage != null || compliance == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.borderColor),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isOffline ? LucideIcons.wifiOff : LucideIcons.alertTriangle,
                  size: 40,
                  color: isOffline ? AppTheme.statusYellow : AppTheme.statusRed,
                ),
                const SizedBox(height: 12),
                Text(
                  isOffline ? 'Backend Offline' : 'Unable to Load Dashboard',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  errorMessage ?? 'Please try again.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _fetchData,
                  icon: const Icon(LucideIcons.refreshCw, size: 16),
                  label: const Text('Retry Connection'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final statusVal =
        compliance!['compliance_status']?.toString().toLowerCase() ?? 'invalid';
    final bool isValid = statusVal == 'valid';
    final bool isExpiring = statusVal == 'expiring';

    final Color heroStart = isValid
        ? AppTheme.emerald600
        : isExpiring
            ? const Color(0xFFD97706)
            : AppTheme.statusRed;
    final Color heroEnd = isValid
        ? const Color(0xFF047857)
        : isExpiring
            ? const Color(0xFFB45309)
            : const Color(0xFFDC2626);

    final stats = compliance!['stats'] is Map
        ? Map<String, dynamic>.from(compliance!['stats'] as Map)
        : <String, dynamic>{};
    final List transitLogs = stats['transit_logs'] is List
        ? stats['transit_logs'] as List
        : const [];

    final List<Map<String, dynamic>> chartRows = taxAnalytics.isNotEmpty
        ? taxAnalytics
        : (stats['history'] is List
            ? (stats['history'] as List)
                .whereType<Map>()
                .map((h) => {
                      'month': h['month']?.toString() ?? '',
                      'total': h['amount'] ?? 0,
                    })
                .toList()
            : []);

    final vehicleType = compliance!['type']?.toString() ?? 'Heavy Wheeler';
    final upcomingBorder =
        stats['upcoming_border']?.toString() ?? 'Route Planner Required';
    final distanceLabel = stats['distance_to_border']?.toString();

    return RefreshIndicator(
      onRefresh: _fetchData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Command Center',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '${widget.vehicleNo} • $vehicleType',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.emerald50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppTheme.statusGreen.withOpacity(0.3),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.server,
                        size: 13,
                        color: AppTheme.emerald600,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Live Database',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.emerald600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Compliance Hero Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [heroStart, heroEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: heroStart.withOpacity(0.24),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  )
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(
                      isValid
                          ? LucideIcons.shieldCheck
                          : isExpiring
                              ? LucideIcons.clock
                              : LucideIcons.alertOctagon,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isValid
                              ? 'CLEAR FOR TRANSIT'
                              : isExpiring
                                  ? 'RENEWAL WARNING'
                                  : 'COMPLIANCE HOLD',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isValid
                              ? 'Green Corridor Active'
                              : isExpiring
                                  ? 'Certificate Expiring Soon'
                                  : 'Expired or Unapproved Docs',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isValid
                              ? 'RC, Insurance & Permit valid in BorderPass DB'
                              : isExpiring
                                  ? 'One or more certificates expire within 30 days'
                                  : 'Update pending/expired certificates in Docs tab',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Metric Grid
            GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.5,
              children: [
                _buildStatCard(
                  'States Crossed',
                  '${stats['states_crossed'] ?? 0}',
                  LucideIcons.map,
                  AppTheme.primary,
                ),
                _buildStatCard(
                  'Taxes Paid',
                  '₹${stats['taxes_paid'] ?? 0}',
                  LucideIcons.indianRupee,
                  AppTheme.statusGreen,
                ),
                _buildStatCard(
                  'Next Border',
                  upcomingBorder,
                  LucideIcons.flag,
                  AppTheme.statusYellow,
                  subtitle: distanceLabel,
                ),
                _buildStatCard(
                  'Driver Identity',
                  compliance!['driver_identity_status']?.toString() ?? 'Verified',
                  LucideIcons.userCheck,
                  Colors.blue,
                  subtitle: compliance!['driver_name']?.toString(),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Quick Actions Row
            if (widget.onNavigateTab != null) ...[
              Row(
                children: [
                  Expanded(
                    child: _quickAction(
                      'Wallet & Toll',
                      LucideIcons.wallet,
                      AppTheme.primary,
                      () => widget.onNavigateTab!(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _quickAction(
                      'Upload Docs',
                      LucideIcons.fileUp,
                      AppTheme.emerald600,
                      () => widget.onNavigateTab!(2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            // 6-Month Tax Analytics Chart
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'State Tax Analytics (6 Months)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (chartRows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'No tax analytics data recorded for this vehicle yet.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 185,
                      child: BarChart(
                        BarChartData(
                          alignment: BarChartAlignment.spaceAround,
                          barTouchData: BarTouchData(enabled: true),
                          titlesData: FlTitlesData(
                            leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (val, meta) {
                                  final idx = val.toInt();
                                  if (idx >= 0 && idx < chartRows.length) {
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        chartRows[idx]['month']?.toString() ?? '',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                            ),
                          ),
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
                          barGroups: chartRows.asMap().entries.map((entry) {
                            final num rawVal =
                                (entry.value['total'] as num?) ??
                                    num.tryParse(
                                        entry.value['total']?.toString() ?? '0') ??
                                    0;
                            return BarChartGroupData(
                              x: entry.key,
                              barRods: [
                                BarChartRodData(
                                  toY: rawVal.toDouble(),
                                  color: AppTheme.primary,
                                  width: 20,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                  ),
                                )
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Recent Transit Logs
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Recent Transit & Toll Log',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      if (widget.onNavigateTab != null)
                        TextButton(
                          onPressed: () => widget.onNavigateTab!(5),
                          child: const Text(
                            'View All',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (transitLogs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          'No transit passages recorded yet. Log a route in Route Planner.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    )
                  else
                    ...transitLogs.map((log) {
                      final row = log is Map ? log : const {};
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.slate100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            LucideIcons.navigation,
                            color: AppTheme.primary,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          row['route']?.toString() ?? 'Interstate Corridor',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          '${row['checkpoint'] ?? 'Checkpost'} • ${row['time'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '₹${row['tax'] ?? 0}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              row['status']?.toString() ?? 'Cleared',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.statusGreen,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickAction(
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color iconColor, {
    String? subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
              Icon(icon, size: 16, color: iconColor),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
