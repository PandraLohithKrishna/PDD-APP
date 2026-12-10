import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class AdminDashboardScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final VoidCallback onLogout;

  const AdminDashboardScreen({
    super.key,
    required this.user,
    required this.onLogout,
  });

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _tabIndex = 0;
  bool loading = true;
  bool isOffline = false;
  String? errorMessage;

  Map<String, dynamic> stats = {};
  List<Map<String, dynamic>> recentActivities = [];
  List<Map<String, dynamic>> vehicles = [];
  List<Map<String, dynamic>> documents = [];
  List<Map<String, dynamic>> taxRates = [];
  List<Map<String, dynamic>> auditLogs = [];

  String vehicleQuery = '';
  String docFilter = 'all';
  String taxQuery = '';

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      loading = true;
      errorMessage = null;
      isOffline = false;
    });

    final results = await Future.wait([
      ApiService.getAdminDashboardStats(),
      ApiService.getAdminVehicles(),
      ApiService.getAdminDocuments(),
      ApiService.getAdminTaxRates(),
      ApiService.getAdminAuditLogs(),
    ]);

    if (!mounted) return;

    final anyUnauthorized = results.any((r) => r['unauthorized'] == true);
    if (anyUnauthorized) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Admin session expired or unauthorized. Sign in again.'),
          backgroundColor: AppTheme.statusRed,
        ),
      );
      widget.onLogout();
      return;
    }

    final statsRes = results[0];
    if (statsRes['status'] != 'success') {
      setState(() {
        isOffline = statsRes['offline'] == true;
        errorMessage = statsRes['message']?.toString() ??
            'Failed to load admin console data.';
        loading = false;
      });
      return;
    }

    setState(() {
      stats = statsRes['stats'] is Map
          ? Map<String, dynamic>.from(statsRes['stats'] as Map)
          : {};
      recentActivities = _mapList(statsRes['recent_activities']);
      vehicles = _mapList(results[1]['vehicles']);
      documents = _mapList(results[2]['documents']);
      taxRates = _mapList(results[3]['rates']);
      auditLogs = _mapList(results[4]['logs']);
      loading = false;
    });
  }

  List<Map<String, dynamic>> _mapList(dynamic raw) {
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  void _handleActionResult(Map<String, dynamic> res) {
    if (!mounted) return;
    if (res['unauthorized'] == true) {
      widget.onLogout();
      return;
    }
    final ok = res['status'] == 'success';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res['message']?.toString() ?? (ok ? 'Action completed.' : 'Action failed.'),
        ),
        backgroundColor: ok ? AppTheme.statusGreen : AppTheme.statusRed,
      ),
    );
    if (ok) {
      _loadAll();
    }
  }

  Future<void> _vehicleAction(String vehicleNo, String action) async {
    final res = await ApiService.adminVehicleAction(
      vehicleNo: vehicleNo,
      action: action,
      adminName: widget.user['name']?.toString(),
    );
    _handleActionResult(res);
  }

  Future<void> _approveDocument(dynamic docId) async {
    final res = await ApiService.adminDocumentAction(
      docId: docId,
      action: 'approve',
    );
    _handleActionResult(res);
  }

  Future<void> _rejectDocumentDialog(dynamic docId) async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Certificate'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Reason for rejection',
            hintText: 'e.g. Blurry image or mismatched registration number',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(
              reasonCtrl.text.trim().isEmpty
                  ? 'Rejected by RTO Admin Officer'
                  : reasonCtrl.text.trim(),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.statusRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirm Reject'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();
    if (reason == null) return;

    final res = await ApiService.adminDocumentAction(
      docId: docId,
      action: 'reject',
      rejectionReason: reason,
    );
    _handleActionResult(res);
  }

  Future<void> _editTaxRateDialog(Map<String, dynamic> rate) async {
    final amountCtrl = TextEditingController(
      text: rate['tax_amount']?.toString() ?? '',
    );
    final newAmount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${rate['state_name']} • ${rate['vehicle_type']}'),
        content: TextField(
          controller: amountCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Tariff Amount (₹)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final parsed = double.tryParse(amountCtrl.text.trim());
              if (parsed != null && parsed >= 0) {
                Navigator.of(ctx).pop(parsed);
              }
            },
            child: const Text('Save Tariff'),
          ),
        ],
      ),
    );
    amountCtrl.dispose();
    if (newAmount == null) return;

    final res = await ApiService.updateAdminTaxRate(
      stateName: rate['state_name']?.toString() ?? '',
      vehicleType: rate['vehicle_type']?.toString() ?? 'Heavy Wheeler',
      taxAmount: newAmount,
      adminName: widget.user['name']?.toString(),
    );
    _handleActionResult(res);
  }

  Future<void> _viewDocument(Map<String, dynamic> doc) async {
    final docId = doc['id'];
    if (docId == null) return;
    final res = await ApiService.getDocumentFileBytes(docId);
    if (!mounted) return;
    if (res['status'] != 'success') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'Unable to open file.'),
          backgroundColor: AppTheme.statusRed,
        ),
      );
      return;
    }
    final bytes = decodeDocumentBytes(res['bytes']);
    final isPdf = (res['contentType']?.toString().toLowerCase().contains('pdf') ??
            false) ||
        (doc['file_path']?.toString().toLowerCase().endsWith('.pdf') ?? false);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${doc['name']} (${doc['vehicle_no']})'),
        content: bytes == null || bytes.isEmpty
            ? const Text('Empty file.')
            : isPdf
                ? Text('PDF file (${(bytes.length / 1024).toStringAsFixed(1)} KB)')
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final adminName = widget.user['name']?.toString() ?? 'RTO Officer';
    final department =
        widget.user['department']?.toString() ?? 'Regulatory Authority';

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.slate800,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'RTO Admin Console',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            Text(
              '$adminName • $department',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, size: 18),
            onPressed: _loadAll,
            tooltip: 'Refresh',
          ),
          IconButton(
            icon: const Icon(LucideIcons.logOut, size: 18),
            onPressed: widget.onLogout,
            tooltip: 'Sign Out',
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : errorMessage != null
              ? _buildErrorState()
              : IndexedStack(
                  index: _tabIndex,
                  children: [
                    _buildOverviewTab(),
                    _buildVehiclesTab(),
                    _buildDocumentsTab(),
                    _buildTaxesTab(),
                    _buildAuditTab(),
                  ],
                ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        onTap: (i) => setState(() => _tabIndex = i),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppTheme.primary,
        unselectedItemColor: AppTheme.textSecondary,
        selectedFontSize: 10,
        unselectedFontSize: 10,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(LucideIcons.layoutDashboard, size: 19),
              label: 'Overview'),
          BottomNavigationBarItem(
              icon: Icon(LucideIcons.truck, size: 19), label: 'Fleet'),
          BottomNavigationBarItem(
              icon: Icon(LucideIcons.fileCheck, size: 19), label: 'Docs'),
          BottomNavigationBarItem(
              icon: Icon(LucideIcons.indianRupee, size: 19), label: 'Taxes'),
          BottomNavigationBarItem(
              icon: Icon(LucideIcons.scrollText, size: 19), label: 'Audit'),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isOffline ? LucideIcons.wifiOff : LucideIcons.alertCircle,
              size: 40,
              color: AppTheme.statusRed,
            ),
            const SizedBox(height: 10),
            Text(errorMessage ?? 'Error', textAlign: TextAlign.center),
            const SizedBox(height: 14),
            ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.55,
            children: [
              _kpi('Total Fleet', '${stats['total_vehicles'] ?? 0}',
                  AppTheme.primary),
              _kpi('Pending Vehicles',
                  '${stats['pending_vehicle_approvals'] ?? 0}', AppTheme.statusYellow),
              _kpi('Pending Docs',
                  '${stats['pending_document_approvals'] ?? 0}', Colors.orange),
              _kpi('Expired Docs', '${stats['expired_documents'] ?? 0}',
                  AppTheme.statusRed),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Recent Regulatory Activities',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (recentActivities.isEmpty)
            const Text('No audit actions recorded yet.')
          else
            ...recentActivities.map(
              (a) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    a['action']?.toString() ?? '',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  subtitle: Text(
                    '${a['target_id'] ?? ''} • ${a['details'] ?? ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Text(
                    a['admin_name']?.toString() ?? '',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVehiclesTab() {
    final q = vehicleQuery.trim().toLowerCase();
    final filtered = vehicles.where((v) {
      if (q.isEmpty) return true;
      return (v['vehicle_no']?.toString().toLowerCase().contains(q) ?? false) ||
          (v['driver_name']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (v) => setState(() => vehicleQuery = v),
            decoration: InputDecoration(
              hintText: 'Search vehicle plate or driver...',
              prefixIcon: const Icon(LucideIcons.search, size: 17),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('No matching vehicles.'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final v = filtered[i];
                    final vNo = v['vehicle_no']?.toString() ?? '';
                    final appStatus =
                        v['approval_status']?.toString().toLowerCase() ??
                            'pending';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                vNo,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              _badge(appStatus),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${v['driver_name'] ?? 'Driver'} • ${v['type'] ?? ''} • Docs ${v['approved_doc_count'] ?? 0}/${v['doc_count'] ?? 0}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              if (appStatus != 'approved')
                                OutlinedButton(
                                  onPressed: () =>
                                      _vehicleAction(vNo, 'approve'),
                                  child: const Text('Approve'),
                                ),
                              if (appStatus != 'rejected')
                                OutlinedButton(
                                  onPressed: () =>
                                      _vehicleAction(vNo, 'reject'),
                                  child: const Text('Reject'),
                                ),
                              if (appStatus == 'suspended')
                                OutlinedButton(
                                  onPressed: () =>
                                      _vehicleAction(vNo, 'reactivate'),
                                  child: const Text('Reactivate'),
                                )
                              else
                                OutlinedButton(
                                  onPressed: () =>
                                      _vehicleAction(vNo, 'suspend'),
                                  child: const Text('Suspend'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDocumentsTab() {
    final filtered = documents.where((d) {
      if (docFilter == 'all') return true;
      return (d['admin_status']?.toString().toLowerCase() ?? 'pending') ==
          docFilter;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            children: ['all', 'pending', 'approved', 'rejected']
                .map(
                  (f) => ChoiceChip(
                    label: Text(f.toUpperCase()),
                    selected: docFilter == f,
                    onSelected: (_) => setState(() => docFilter = f),
                  ),
                )
                .toList(),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('No documents in this filter.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final d = filtered[i];
                    final adminStatus =
                        d['admin_status']?.toString().toLowerCase() ?? 'pending';
                    final hasFile = d['file_path'] != null &&
                        d['file_path'].toString().trim().isNotEmpty;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${d['name']} • ${d['vehicle_no']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              _badge(adminStatus),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Driver: ${d['driver_name'] ?? ''} • Expiry: ${d['expiry'] ?? 'N/A'} (${d['status'] ?? ''})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              if (hasFile)
                                OutlinedButton.icon(
                                  onPressed: () => _viewDocument(d),
                                  icon: const Icon(LucideIcons.eye, size: 14),
                                  label: const Text('View File'),
                                ),
                              ElevatedButton(
                                onPressed: () => _approveDocument(d['id']),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.statusGreen,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Approve'),
                              ),
                              OutlinedButton(
                                onPressed: () => _rejectDocumentDialog(d['id']),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.statusRed,
                                ),
                                child: const Text('Reject'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTaxesTab() {
    final q = taxQuery.trim().toLowerCase();
    final filtered = taxRates.where((r) {
      if (q.isEmpty) return true;
      return (r['state_name']?.toString().toLowerCase().contains(q) ?? false) ||
          (r['vehicle_type']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (v) => setState(() => taxQuery = v),
            decoration: InputDecoration(
              hintText: 'Filter state or vehicle class...',
              prefixIcon: const Icon(LucideIcons.search, size: 17),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('No tax tariff records found.'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final r = filtered[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(
                          '${r['state_name']} (${r['vehicle_type']})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '₹${r['tax_amount']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: AppTheme.primary,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(LucideIcons.pencil, size: 16),
                              onPressed: () => _editTaxRateDialog(r),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAuditTab() {
    if (auditLogs.isEmpty) {
      return const Center(child: Text('No audit logs recorded yet.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: auditLogs.length,
      itemBuilder: (_, i) {
        final log = auditLogs[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const Icon(LucideIcons.scrollText, color: AppTheme.primary),
            title: Text(
              '${log['action']} • ${log['target_id'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            subtitle: Text(
              '${log['details'] ?? ''}\nBy ${log['admin_name'] ?? ''} at ${log['created_at'] ?? ''}',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        );
      },
    );
  }

  Widget _kpi(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String status) {
    final s = status.toLowerCase();
    final Color color = s == 'approved'
        ? AppTheme.statusGreen
        : (s == 'rejected' || s == 'suspended')
            ? AppTheme.statusRed
            : AppTheme.statusYellow;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        s.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
