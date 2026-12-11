import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';

class DashboardScreen extends StatefulWidget {
  final String vehicleNo;
  final void Function(int tabIndex)? onNavigateTab;
  final VoidCallback? onSessionExpired;

  const DashboardScreen({
    super.key,
    required this.vehicleNo,
    this.onNavigateTab,
    this.onSessionExpired,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool loading = true;
  Map<String, dynamic>? errorResponse;
  Map<String, dynamic>? compliance;
  List<Map<String, dynamic>> documents = [];
  List<Map<String, dynamic>> taxAnalytics = [];
  List<Map<String, dynamic>> recentTrips = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() {
      loading = true;
      errorResponse = null;
    });

    final results = await Future.wait([
      ApiService.getCompliance(widget.vehicleNo),
      ApiService.getDocuments(widget.vehicleNo),
      ApiService.getTaxAnalytics(widget.vehicleNo),
      ApiService.getTransitHistory(widget.vehicleNo),
    ]);

    if (!mounted) return;
    final compRes = results[0];
    final docsRes = results[1];
    final analyticsRes = results[2];
    final tripsRes = results[3];

    if (compRes['status'] == 'success') {
      final rawDocs = docsRes['documents'];
      final rawAnalytics = analyticsRes['analytics'];
      final rawTrips = tripsRes['trips'];

      setState(() {
        compliance = compRes;
        documents = rawDocs is List
            ? rawDocs
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : [];
        taxAnalytics = rawAnalytics is List
            ? rawAnalytics
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : [];
        recentTrips = rawTrips is List
            ? rawTrips
                .whereType<Map>()
                .take(3)
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : [];
        loading = false;
      });
    } else {
      setState(() {
        compliance = null;
        errorResponse = compRes;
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

    if (errorResponse != null || compliance == null) {
      return BpErrorCard(
        response: errorResponse,
        fallbackMessage: 'Failed to load compliance dashboard.',
        onRetry: _fetchData,
        onSignOut: widget.onSessionExpired,
      );
    }

    final statusVal =
        compliance!['compliance_status']?.toString().toLowerCase() ?? 'invalid';
    final bool isClear = statusVal == 'valid';
    final bool isExpired = statusVal == 'invalid' || statusVal == 'expired';

    final Color statusBorderColor = isClear
        ? AppTheme.statusGreen
        : isExpired
            ? AppTheme.statusRed
            : AppTheme.statusYellow;

    final stats = compliance!['stats'] is Map
        ? Map<String, dynamic>.from(compliance!['stats'] as Map)
        : <String, dynamic>{};

    final List<Map<String, dynamic>> chartRows = taxAnalytics.isNotEmpty
        ? taxAnalytics
        : (stats['history'] is List
            ? (stats['history'] as List)
                .whereType<Map>()
                .map((h) => {
                      'month': h['month']?.toString() ?? '',
                      'stateTax': _parseNum(h['amount']),
                      'tollCharges': 0.0,
                      'total': _parseNum(h['amount']),
                    })
                .toList()
            : []);

    final vehicleType = compliance!['type']?.toString() ?? 'Heavy Wheeler';
    final driverName =
        compliance!['driver_name']?.toString() ?? 'Registered Driver';

    return RefreshIndicator(
      onRefresh: _fetchData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Header matching website Dashboard.jsx
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Fleet Command Center',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Active Commercial Vehicle: ${widget.vehicleNo}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _fetchData,
                  tooltip: 'Refresh Data',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: AppTheme.borderColor),
                    ),
                  ),
                  icon: const Icon(
                    LucideIcons.refreshCw,
                    size: 16,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Main Status Hero Card (white card with 4px left status border like Dashboard.jsx)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: statusBorderColor, width: 4),
                  ),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          const Text(
                            'INTERSTATE CORRIDOR STATUS',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          isClear
                              ? BpStatusBadge.valid('Cleared For Transit')
                              : isExpired
                                  ? BpStatusBadge.expired(
                                      'Action Required: Expired')
                                  : BpStatusBadge.expiring(
                                      'Caution: Expiring Soon'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isClear
                          ? 'All Clear for Interstate Highway Transit'
                          : isExpired
                              ? 'Checkpost Entry Warning: Expired Certificates'
                              : 'Attention: Review Expiring Certificates Soon',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isClear
                          ? 'Vehicle documents meet statutory permit, insurance, and tax mandates stored in BorderPass.'
                          : 'One or more certificates need renewal or RTO admin approval in the Digital Locker.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    if (widget.onNavigateTab != null) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => widget.onNavigateTab!(1),
                            icon: const Icon(LucideIcons.navigation, size: 15),
                            label: const Text('Plan Next Route'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => widget.onNavigateTab!(2),
                            icon: const Icon(LucideIcons.fileText, size: 15),
                            label: const Text('Manage Locker'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Vehicle Specifications Card (matches Dashboard.jsx lines 250-283)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(LucideIcons.truck,
                          size: 17, color: AppTheme.primary),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Vehicle Specifications',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _specRow('Registration Number', widget.vehicleNo,
                      monospace: true),
                  _specRow(
                    'Classification',
                    vehicleType,
                    valueColor: AppTheme.primary,
                  ),
                  _specRow('Registered Operator', driverName),
                  _specRow(
                    'Upcoming Border',
                    stats['upcoming_border']?.toString() ?? 'No Active Trip',
                    showDivider: false,
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceSubtle,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: const Text(
                      'National Permit transit status follows active verified certificates in the BorderPass database.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 6-Month Interstate Tax & Toll Analytics Chart
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        LucideIcons.trendingUp,
                        size: 17,
                        color: AppTheme.primary,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '6-Month Interstate Tax & Toll Analytics',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Historical audit of state border road taxes and highway ledger debits.',
                    style:
                        TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  const Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      _LegendDot(
                          color: AppTheme.primary, label: 'State Border Tax'),
                      _LegendDot(
                          color: AppTheme.secondary, label: 'Toll Charges'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (chartRows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'No tax analytics recorded for this vehicle yet.',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 190,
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
                                        chartRows[idx]['month']?.toString() ??
                                            '',
                                        style: const TextStyle(
                                          fontSize: 10.5,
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
                          gridData: const FlGridData(
                            show: true,
                            drawVerticalLine: false,
                          ),
                          borderData: FlBorderData(show: false),
                          barGroups: chartRows.asMap().entries.map((entry) {
                            final stateTax = _parseNum(entry.value['stateTax']);
                            final toll = _parseNum(entry.value['tollCharges']);
                            return BarChartGroupData(
                              x: entry.key,
                              barsSpace: 4,
                              barRods: [
                                BarChartRodData(
                                  toY: stateTax,
                                  color: AppTheme.primary,
                                  width: 11,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                                BarChartRodData(
                                  toY: toll,
                                  color: AppTheme.secondary,
                                  width: 11,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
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

            // Mandatory Compliance Matrix preview (matches Dashboard.jsx lines 338-371)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Icon(
                        LucideIcons.fileText,
                        size: 17,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Mandatory Compliance Matrix',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (widget.onNavigateTab != null) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => widget.onNavigateTab!(2),
                          child: const Text(
                            'View All →',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (documents.isEmpty)
                    const Text(
                      'No certificates uploaded yet.',
                      style: TextStyle(
                          fontSize: 12.5, color: AppTheme.textSecondary),
                    )
                  else
                    ...documents.take(5).map((doc) {
                      final adminStatus =
                          doc['admin_status']?.toString().toLowerCase() ??
                              'approved';
                      final validity =
                          doc['status']?.toString().toLowerCase() ?? 'valid';
                      BpStatusBadge badge;
                      if (adminStatus == 'pending') {
                        badge = BpStatusBadge.pending('Pending Review');
                      } else if (adminStatus == 'rejected') {
                        badge = BpStatusBadge.expired('Rejected');
                      } else if (validity == 'valid') {
                        badge = BpStatusBadge.valid('Approved & Valid');
                      } else if (validity == 'expiring') {
                        badge = BpStatusBadge.expiring('Expiring Soon');
                      } else {
                        badge = BpStatusBadge.expired('Expired');
                      }

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (doc['name'] ??
                                            doc['type'] ??
                                            'Certificate')
                                        .toString(),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    'Exp: ${doc['expiry'] ?? 'Not Uploaded'}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            badge,
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Recent Transit Corridors (matches Dashboard.jsx lines 375-417)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Icon(
                        LucideIcons.clock,
                        size: 17,
                        color: AppTheme.secondary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Recent Transit Corridors',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (widget.onNavigateTab != null) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => widget.onNavigateTab!(4),
                          child: const Text(
                            'Full Ledger →',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.secondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (recentTrips.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: Text(
                          'No recent trips on ledger. Dispatch a transit journey from Route Planner.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    )
                  else
                    ...recentTrips.map((t) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${t['start_location'] ?? ''} → ${t['end_location'] ?? ''}',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    t['created_at']?.toString() ?? '',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '₹${t['total_tax'] ?? 0}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primary,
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

  static double _parseNum(dynamic raw) {
    if (raw is num) return raw.toDouble();
    final cleaned = (raw?.toString() ?? '0').replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(cleaned) ?? 0.0;
  }

  Widget _specRow(
    String label,
    String value, {
    bool monospace = false,
    Color? valueColor,
    bool showDivider = true,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: showDivider
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
            )
          : null,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            flex: 2,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                fontFamily: monospace ? 'monospace' : null,
                color: valueColor ?? AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
      ],
    );
  }
}
