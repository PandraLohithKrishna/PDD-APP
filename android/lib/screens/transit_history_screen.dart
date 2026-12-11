import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';

/// Safely parses numeric, numeric-string, currency-formatted, null, or malformed
/// `total_tax` payloads into a finite `double`.
double parseTaxAmount(dynamic raw) {
  if (raw == null) return 0.0;
  if (raw is num) {
    return raw.isFinite ? raw.toDouble() : 0.0;
  }
  final cleaned = raw
      .toString()
      .trim()
      .replaceAll('₹', '')
      .replaceAll(',', '')
      .replaceAll(' ', '');
  if (cleaned.isEmpty) return 0.0;
  final parsed = double.tryParse(cleaned);
  if (parsed == null || !parsed.isFinite) return 0.0;
  return parsed;
}

/// Formats parsed border tax totals cleanly for display.
String formatTaxRupees(dynamic raw) {
  final amount = parseTaxAmount(raw);
  if ((amount - amount.roundToDouble()).abs() < 0.005) {
    return '₹${amount.round()}';
  }
  return '₹${amount.toStringAsFixed(2)}';
}

class TransitHistoryScreen extends StatefulWidget {
  final String vehicleNo;
  final VoidCallback? onNewDispatch;
  final VoidCallback? onSessionExpired;

  const TransitHistoryScreen({
    super.key,
    required this.vehicleNo,
    this.onNewDispatch,
    this.onSessionExpired,
  });

  @override
  State<TransitHistoryScreen> createState() => _TransitHistoryScreenState();
}

class _TransitHistoryScreenState extends State<TransitHistoryScreen> {
  bool loading = true;
  Map<String, dynamic>? errorResponse;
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
      errorResponse = null;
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
        errorResponse = res;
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
      final taxA = parseTaxAmount(a['total_tax']);
      final taxB = parseTaxAmount(b['total_tax']);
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
    final double totalTaxes = trips.fold<double>(
      0.0,
      (sum, item) => sum + parseTaxAmount(item['total_tax']),
    );

    if (loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }

    if (errorResponse != null) {
      return BpErrorCard(
        response: errorResponse,
        fallbackMessage: 'Failed to load transit history.',
        onRetry: _fetchTrips,
        onSignOut: widget.onSessionExpired,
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Transit History Ledger',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                          letterSpacing: -0.35,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Audited interstate dispatches for ${widget.vehicleNo}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.onNewDispatch != null)
                  ElevatedButton.icon(
                    onPressed: widget.onNewDispatch,
                    icon: const Icon(LucideIcons.navigation, size: 14),
                    label: const Text('Dispatch'),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Metrics Banner matching website TransitHistory.jsx
            Row(
              children: [
                Expanded(
                  child: _summaryTile(
                    'Total Interstate Trips',
                    '${trips.length}',
                    LucideIcons.navigation,
                    AppTheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _summaryTile(
                    'Audited Border Taxes',
                    formatTaxRupees(totalTaxes),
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
                    decoration: const InputDecoration(
                      hintText: 'Search state or checkpost...',
                      prefixIcon: Icon(LucideIcons.search, size: 17),
                      contentPadding: EdgeInsets.symmetric(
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
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderStrong),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: sortBy,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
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
            const SizedBox(height: 14),

            if (visibleTrips.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  children: [
                    const Icon(
                      LucideIcons.navigation,
                      size: 30,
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
                final taxFormatted = formatTaxRupees(trip['total_tax']);
                final createdAt = trip['created_at']?.toString() ?? '';

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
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
                          const SizedBox(width: 8),
                          Text(
                            taxFormatted,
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
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                          BpStatusBadge.valid(status),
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
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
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
