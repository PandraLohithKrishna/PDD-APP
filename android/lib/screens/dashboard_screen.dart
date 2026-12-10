import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class DashboardScreen extends StatefulWidget {
  final String activeVehicle;

  const DashboardScreen({Key? key, required this.activeVehicle}) : super(key: key);

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? data;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => isLoading = true);
    final res = await ApiService.getCompliance(widget.activeVehicle);
    if (mounted) {
      setState(() {
        data = res;
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Scaffold(
        backgroundColor: AppTheme.bgColor,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final isClear = data?['compliance_status'] == 'valid';
    final stats = data?['stats'] ?? {};
    final history = (stats['history'] as List<dynamic>?) ?? [];
    final transitLogs = (stats['transit_logs'] as List<dynamic>?) ?? [];

    return Scaffold(
      backgroundColor: AppTheme.bgColor,
      body: RefreshIndicator(
        onRefresh: _fetchData,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Page Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Command Center',
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppTheme.primaryDark),
                        ),
                        Text(
                          'Transit Vehicle: ${data?['vehicle'] ?? widget.activeVehicle}',
                          style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.checkCircle2, size: 14, color: AppTheme.statusGreen),
                        SizedBox(width: 4),
                        Text(
                          'VAHAN Active',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.statusGreen),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              
              // Hero Clearance Card
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isClear 
                        ? [const Color(0xFF059669), const Color(0xFF10B981)] 
                        : [const Color(0xFFD97706), const Color(0xFFF59E0B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: (isClear ? const Color(0xFF10B981) : const Color(0xFFF59E0B)).withOpacity(0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    )
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 60, height: 60,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isClear ? LucideIcons.shieldCheck : LucideIcons.shieldAlert,
                        size: 34,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isClear ? 'SYSTEMS NOMINAL • GREEN CHANNEL' : 'ATTENTION REQUIRED',
                            style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.0),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isClear ? 'Cleared for Transit' : 'Documents Expiring Soon',
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isClear 
                              ? "All verified vehicle documents are validated for national highway transit."
                              : "One or more documents require renewal before border arrival.",
                            style: const TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              
              // Quick Insights Stack
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.borderColor),
                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(LucideIcons.fileText, size: 16, color: AppTheme.primary),
                              SizedBox(width: 6),
                              Text('DOCUMENT HEALTH', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isClear ? '100% Valid' : 'Renewal Needed',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: isClear ? AppTheme.statusGreen : const Color(0xFFD97706),
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text('RC & Permits Active', style: TextStyle(fontSize: 10, color: AppTheme.textTertiary)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.borderColor),
                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(LucideIcons.mapPin, size: 16, color: Color(0xFFD97706)),
                              SizedBox(width: 6),
                              Text('NEXT BORDER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${stats['upcoming_border'] ?? 'Maharashtra'}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppTheme.primaryDark),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Est. ${stats['distance_to_border'] ?? '45km'} away',
                            style: const TextStyle(fontSize: 10, color: AppTheme.textTertiary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Vehicle & Driver Identity Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.borderColor),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(LucideIcons.truck, size: 18, color: AppTheme.primary),
                        SizedBox(width: 8),
                        Text('Vehicle & Driver Identity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.primaryDark)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildIdRow('Registration', data?['vehicle'] ?? widget.activeVehicle),
                    _buildIdRow('Registered Driver', data?['driver_name'] ?? 'Driver'),
                    _buildIdRow('Contact Phone', data?['driver_phone'] ?? '---'),
                    _buildIdRow('Driver Identity', data?['driver_identity_status'] == 'verified' ? 'Verified Driver' : 'Pending Verification', isBadge: true),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // State Tax Analytics Chart
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.borderColor),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(LucideIcons.activity, size: 18, color: AppTheme.primary),
                            SizedBox(width: 8),
                            Text('State Tax Analytics', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.primaryDark)),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: AppTheme.bgColor, borderRadius: BorderRadius.circular(8)),
                          child: Text('${stats['taxes_paid'] ?? '₹0'} Total', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.primaryDark)),
                        )
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 110,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: history.map<Widget>((m) {
                          double h = double.tryParse((m['height'] ?? '2%').replaceAll('%', '')) ?? 5;
                          if (h < 5) h = 5;
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                width: 26,
                                height: h,
                                decoration: BoxDecoration(
                                  color: AppTheme.primary,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(m['month'] ?? '', style: const TextStyle(fontSize: 10, color: AppTheme.textTertiary, fontWeight: FontWeight.bold))
                            ],
                          );
                        }).toList(),
                      ),
                    )
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Recent Transit History
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.borderColor),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(LucideIcons.clock, size: 18, color: AppTheme.primary),
                        SizedBox(width: 8),
                        Text('Recent Transit History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.primaryDark)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (transitLogs.isEmpty)
                      const Text('Ready for interstate journey logging', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13))
                    else
                      ...transitLogs.map((log) => _buildLogItem(
                        log['title'] ?? 'Transit Log',
                        log['detail'] ?? '',
                        log['time'] ?? 'Now',
                        log['type'] == 'payment' ? AppTheme.statusGreen : AppTheme.primary,
                      )).toList(),
                  ],
                ),
              ),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIdRow(String label, String value, {bool isBadge = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
          if (isBadge)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFD1FAE5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.userCheck, size: 12, color: AppTheme.statusGreen),
                  const SizedBox(width: 4),
                  Text(value, style: const TextStyle(color: AppTheme.statusGreen, fontWeight: FontWeight.w800, fontSize: 11)),
                ],
              ),
            )
          else
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppTheme.primaryDark)),
        ],
      ),
    );
  }

  Widget _buildLogItem(String title, String subtitle, String time, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
              ],
            ),
          ),
          Text(time, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textTertiary))
        ],
      ),
    );
  }
}
