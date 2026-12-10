import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class TransitHistoryScreen extends StatefulWidget {
  final String vehicleNo;

  const TransitHistoryScreen({super.key, required this.vehicleNo});

  @override
  State<TransitHistoryScreen> createState() => _TransitHistoryScreenState();
}

class _TransitHistoryScreenState extends State<TransitHistoryScreen> {
  bool loading = true;
  bool isOffline = false;
  String? errorMessage;
  List<Map<String, dynamic>> trips = [];
  String searchQuery = '';
  String sortBy = 'date-desc';

  @override
  void initState() {
    super.initState();
    _fetchTrips();
  }

  Future<void> _fetchTrips() async {
    setState(() {
      loading = true;
      errorMessage = null;
      isOffline = false;
    });

    final res = await ApiService.getTransitHistory(widget.vehicleNo);
    if (!mounted) return;

    if (res['status'] == 'success') {
      final rawTrips = res['trips'];
      setState(() {
        trips = rawTrips is List
            ? rawTrips
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : [];
        loading = false;
      });
    } else {
      setState(() {
        trips = [];
        isOffline = res['offline'] == true;
        errorMessage =
            res['message']?.toString() ?? 'Failed to load transit history.';
        loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredTrips {
    final q = searchQuery.trim().toLowerCase();
    final filtered = trips.where((t) {
      if (q.isEmpty) return true;
      final start = t['start_location']?.toString().toLowerCase() ?? '';
      final end = t['end_location']?.toString().toLowerCase() ?? '';
      final inter = t['intermediate']?.toString().toLowerCase() ?? '';
      final checkpost = t['checkpoint']?.toString().toLowerCase() ?? '';
      return start.contains(q) ||
          end.contains(q) ||
          inter.contains(q) ||
          checkpost.contains(q);
    }).toList();

    filtered.sort((a, b) {
      final num taxA = (a['total_tax'] as num?) ??
          num.tryParse(a['total_tax']?.toString() ?? '0') ??
          0;
      final num taxB = (b['total_tax'] as num?) ??
          num.tryParse(b['total_tax']?.toString() ?? '0') ??
          0;
      final dateA = DateTime.tryParse(a['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final dateB = DateTime.tryParse(b['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);

      switch (sortBy) {
        case 'date-asc':
          return dateA.compareTo(dateB);
        case 'tax-high':
          return taxB.compareTo(taxA);
        case 'tax-low':
          return taxA.compareTo(taxB);
        case 'date-desc':
        default:
          return dateB.compareTo(dateA);
      }
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final visibleTrips = _filteredTrips;
    final num totalTaxes = trips.fold<num>(
      0,
      (sum, item) =>
          sum +
          ((item['total_tax'] as num?) ??
              num.tryParse(item['total_tax']?.toString() ?? '0') ??
              0),
    );

    if (loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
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
                  size: 36,
                  color: AppTheme.statusRed,
                ),
                const SizedBox(height: 10),
                Text(
                  errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _fetchTrips,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchTrips,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Transit History',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            Text(
              'Logged interstate trips for ${widget.vehicleNo}',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 16),

            // Summary Row
            Row(
              children: [
                Expanded(
                  child: _summaryTile(
                    'Total Trips',
                    '${trips.length}',
                    LucideIcons.navigation,
                    AppTheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _summaryTile(
                    'Total Tax Logged',
                    '₹$totalTaxes',
                    LucideIcons.indianRupee,
                    AppTheme.statusGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Search & Sort
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Search origin, destination...',
                      prefixIcon: const Icon(LucideIcons.search, size: 17),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: AppTheme.borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: AppTheme.borderColor),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: sortBy,
                      items: const [
                        DropdownMenuItem(
                            value: 'date-desc', child: Text('Newest')),
                        DropdownMenuItem(
                            value: 'date-asc', child: Text('Oldest')),
                        DropdownMenuItem(
                            value: 'tax-high', child: Text('Tax High')),
                        DropdownMenuItem(
                            value: 'tax-low', child: Text('Tax Low')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => sortBy = val);
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (visibleTrips.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  children: [
                    const Icon(
                      LucideIcons.navigation,
                      size: 32,
                      color: AppTheme.textSecondary,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      trips.isEmpty
                          ? 'No trips logged yet for ${widget.vehicleNo}.'
                          : 'No matching trips for "$searchQuery".',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              )
            else
              ...visibleTrips.map((trip) {
                final start = trip['start_location']?.toString() ?? '';
                final end = trip['end_location']?.toString() ?? '';
                final intermediate = trip['intermediate']?.toString() ?? '';
                final checkpoint =
                    trip['checkpoint']?.toString() ?? '$end Checkpost';
                final status = trip['status']?.toString() ?? 'Cleared';
                final tax = trip['total_tax'] ?? 0;
                final createdAt = trip['created_at']?.toString() ?? '';

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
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
                              '$start -> $end',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            '₹$tax',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                      if (intermediate.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Transit via: $intermediate',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '$checkpoint • $createdAt',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.emerald50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              status,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.emerald600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _summaryTile(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                  ),
                ),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
