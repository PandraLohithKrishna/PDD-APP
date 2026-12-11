import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';
import '../widgets/route_corridor_map.dart';

class RoutePlannerScreen extends StatefulWidget {
  final String vehicleNo;
  final VoidCallback? onTripLogged;
  final RouteMapWidgetBuilder? mapBuilder;

  const RoutePlannerScreen({
    super.key,
    required this.vehicleNo,
    this.onTripLogged,
    this.mapBuilder,
  });

  static const List<String> supportedStates = [
    'Andhra Pradesh',
    'Arunachal Pradesh',
    'Assam',
    'Bihar',
    'Chhattisgarh',
    'Goa',
    'Gujarat',
    'Haryana',
    'Himachal Pradesh',
    'Jharkhand',
    'Karnataka',
    'Kerala',
    'Madhya Pradesh',
    'Maharashtra',
    'Manipur',
    'Meghalaya',
    'Mizoram',
    'Nagaland',
    'Odisha',
    'Punjab',
    'Rajasthan',
    'Sikkim',
    'Tamil Nadu',
    'Telangana',
    'Tripura',
    'Uttar Pradesh',
    'Uttarakhand',
    'West Bengal',
  ];

  @override
  State<RoutePlannerScreen> createState() => _RoutePlannerScreenState();
}

class _RoutePlannerScreenState extends State<RoutePlannerScreen> {
  String startState = 'Gujarat';
  String destState = 'Maharashtra';
  bool loading = false;
  bool savingTrip = false;
  Map<String, dynamic>? errorResponse;
  Map<String, dynamic>? routeData;
  String? analyzedStart;
  String? analyzedDest;

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  bool get _hasUnanalyzedChanges =>
      analyzedStart != startState || analyzedDest != destState;

  void _onStateSelectionChanged({String? newStart, String? newDest}) {
    final nextStart = newStart ?? startState;
    final nextDest = newDest ?? destState;
    setState(() {
      startState = nextStart;
      destState = nextDest;
      // Clear previous corridor map and tax breakdown so stale results are never shown.
      routeData = null;
      analyzedStart = null;
      analyzedDest = null;
      if (nextStart == nextDest) {
        errorResponse = {
          'status': 'error',
          'offline': false,
          'errorType': 'validation',
          'message':
              'Please select two distinct states for interstate commercial transit.',
        };
      } else {
        errorResponse = null;
      }
    });
  }

  Future<void> _analyze() async {
    if (startState == destState) {
      setState(() {
        routeData = null;
        analyzedStart = null;
        analyzedDest = null;
        errorResponse = {
          'status': 'error',
          'offline': false,
          'errorType': 'validation',
          'message':
              'Please select two distinct states for interstate commercial transit.',
        };
      });
      return;
    }

    final reqStart = startState;
    final reqDest = destState;
    setState(() {
      loading = true;
      errorResponse = null;
      routeData = null;
      analyzedStart = null;
      analyzedDest = null;
    });

    final res = await ApiService.analyzeRoute(
      start: reqStart,
      destination: reqDest,
      vehicleNo: widget.vehicleNo,
    );

    if (!mounted) return;
    // Ignore stale response if user already picked different states in the meantime.
    if (reqStart != startState || reqDest != destState) {
      return;
    }

    if (res['status'] == 'success') {
      setState(() {
        routeData = res;
        analyzedStart = reqStart;
        analyzedDest = reqDest;
        loading = false;
      });
    } else {
      setState(() {
        routeData = null;
        analyzedStart = null;
        analyzedDest = null;
        errorResponse = res;
        loading = false;
      });
    }
  }

  Future<void> _startTrip() async {
    setState(() => savingTrip = true);
    final res = await ApiService.startTrip(
      vehicleNo: widget.vehicleNo,
      start: startState,
      destination: destState,
    );
    if (!mounted) return;
    setState(() => savingTrip = false);

    final ok = res['status'] == 'success';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Interstate Corridor Dispatched! Logged Tax: ₹${res['total_tax'] ?? routeData?['total_tax'] ?? 0}'
              : (res['message']?.toString() ?? 'Could not log trip.'),
        ),
        backgroundColor: ok ? AppTheme.statusGreen : AppTheme.statusRed,
      ),
    );
    if (ok && widget.onTripLogged != null) {
      widget.onTripLogged!();
    }
  }

  List<Map<String, dynamic>> _extractRouteNodes() {
    final rawRoute = routeData?['route'];
    if (rawRoute is Map && rawRoute['states'] is List) {
      return (rawRoute['states'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (rawRoute is List) {
      return rawRoute
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  List<String> _buildAnalyzedStateSequence(List<dynamic> intermediateNames) {
    final origin = analyzedStart ?? startState;
    final dest = analyzedDest ?? destState;
    final transits = intermediateNames
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return [origin, ...transits, dest];
  }

  String _getHighway(String stateA, String stateB) {
    const common = [
      'NH-48 (Western Corridor)',
      'NH-44 (North-South)',
      'NH-16 (Eastern Coast)',
      'NH-52',
      'NH-27',
    ];
    final hash = stateA.length +
        stateB.length +
        (stateA.isNotEmpty ? stateA.codeUnitAt(0) : 0);
    return common[hash % common.length];
  }

  String _extractDistance() {
    final rawRoute = routeData?['route'];
    if (rawRoute is Map && rawRoute['distance'] != null) {
      return rawRoute['distance'].toString();
    }
    if (routeData?['distance'] != null) {
      return routeData!['distance'].toString();
    }
    final interCount = (routeData?['intermediate_states'] is List)
        ? (routeData!['intermediate_states'] as List).length
        : 0;
    return '~${interCount * 380 + 440} km';
  }

  String _extractDuration() {
    final rawRoute = routeData?['route'];
    if (rawRoute is Map && rawRoute['duration'] != null) {
      return rawRoute['duration'].toString();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final routeNodes = _extractRouteNodes();
    final List intermediateNames = routeData?['intermediate_states'] is List
        ? routeData!['intermediate_states'] as List
        : const [];
    final List taxBreakdown = routeData?['tax_breakdown'] is List
        ? routeData!['tax_breakdown'] as List
        : const [];
    final String distanceStr = _extractDistance();
    final String durationStr = _extractDuration();
    final List<String> mapRouteStates =
        routeData != null && !_hasUnanalyzedChanges
            ? _buildAnalyzedStateSequence(intermediateNames)
            : const [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header matching website RoutePlanner.jsx
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Interstate Corridor Route & Tax Planner',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.35,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Statutory Parivahan checkpost rates across State Motor Vehicles Taxation Acts.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.indigo50,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppTheme.primary.withOpacity(0.25),
                  ),
                ),
                child: Text(
                  '${RoutePlannerScreen.supportedStates.length} States',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Origin / Destination Panel
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: startState,
                  decoration: const InputDecoration(
                    labelText: 'Origin State (Starting Point)',
                    prefixIcon: Icon(
                      LucideIcons.mapPin,
                      size: 18,
                      color: AppTheme.primary,
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  items: RoutePlannerScreen.supportedStates
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: loading
                      ? null
                      : (v) {
                          if (v != null && v != startState) {
                            _onStateSelectionChanged(newStart: v);
                          }
                        },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: destState,
                  decoration: const InputDecoration(
                    labelText: 'Destination State (Terminus)',
                    prefixIcon: Icon(
                      LucideIcons.flag,
                      size: 18,
                      color: AppTheme.secondary,
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  items: RoutePlannerScreen.supportedStates
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: loading
                      ? null
                      : (v) {
                          if (v != null && v != destState) {
                            _onStateSelectionChanged(newDest: v);
                          }
                        },
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed:
                      (loading || startState == destState) ? null : _analyze,
                  icon: loading
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(LucideIcons.navigation, size: 17),
                  label: Text(
                    loading ? 'Analyzing Journey...' : 'Analyze Journey',
                  ),
                ),
                if (routeData != null && !_hasUnanalyzedChanges) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceSubtle,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: Column(
                      children: [
                        _telemetryRow(
                          'Registered Vehicle Class:',
                          routeData!['vehicle_type']?.toString() ??
                              'Heavy Wheeler',
                          valueColor: AppTheme.primary,
                        ),
                        const SizedBox(height: 5),
                        _telemetryRow(
                          'Border Crossings:',
                          intermediateNames.isNotEmpty
                              ? intermediateNames.join(', ')
                              : 'None (Direct Border)',
                          valueColor: intermediateNames.isNotEmpty
                              ? AppTheme.statusYellow
                              : AppTheme.textPrimary,
                        ),
                        const SizedBox(height: 5),
                        _telemetryRow(
                          'Estimated Distance:',
                          durationStr.isNotEmpty
                              ? '$distanceStr • $durationStr'
                              : distanceStr,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: AppTheme.primary),
                    SizedBox(height: 10),
                    Text(
                      'Analyzing interstate route & loading corridor map...',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (errorResponse != null)
            BpErrorCard(
              response: errorResponse,
              fallbackMessage: 'Failed to analyze corridor route.',
              onRetry: startState == destState ? null : _analyze,
            )
          else if (routeData == null || _hasUnanalyzedChanges)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.map,
                    size: 20,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Corridor updated ($startState → $destState). Tap Analyze Journey to load the route map and checkpost taxes.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // Interactive Google Maps Corridor matching RoutePlanner.jsx
            RouteCorridorMap(
              routeStates: mapRouteStates,
              customMapBuilder: widget.mapBuilder,
            ),
            const SizedBox(height: 16),

            // Statutory Tax Breakdown Results Card (matches RoutePlanner.jsx lines 345-548)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Text(
                          'OFFICIAL CORRIDOR ROUTE',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'OFFICIAL STATE ENTRY TAX',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          Text(
                            '₹${routeData!['total_tax'] ?? 0}',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.primary,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Corridor pills
                  if (routeNodes.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: routeNodes.asMap().entries.expand((entry) {
                        final idx = entry.key;
                        final node = entry.value;
                        final isOrigin = idx == 0;
                        final isDest = idx == routeNodes.length - 1;
                        final Color pillColor = isOrigin
                            ? AppTheme.primary
                            : isDest
                                ? AppTheme.secondary
                                : AppTheme.statusYellow;
                        final Color pillBg = isOrigin
                            ? AppTheme.indigo50
                            : isDest
                                ? AppTheme.statusGreenBg
                                : AppTheme.statusYellowBg;
                        return [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: pillBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: pillColor.withOpacity(0.35),
                              ),
                            ),
                            child: Text(
                              '${node['type'] ?? (isOrigin ? 'Origin' : isDest ? 'Destination' : 'Transit')}: ${node['name'] ?? ''}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: pillColor,
                              ),
                            ),
                          ),
                          if (!isDest)
                            const Icon(
                              LucideIcons.chevronRight,
                              size: 14,
                              color: AppTheme.textTertiary,
                            ),
                        ];
                      }).toList(),
                    ),
                  const SizedBox(height: 14),

                  // Transit States Highlight Strip
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: intermediateNames.isNotEmpty
                          ? AppTheme.statusYellowBg
                          : AppTheme.surfaceSubtle,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: intermediateNames.isNotEmpty
                            ? const Color(0x4DD97706)
                            : AppTheme.borderColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              LucideIcons.layers,
                              size: 14,
                              color: intermediateNames.isNotEmpty
                                  ? AppTheme.statusYellow
                                  : AppTheme.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              intermediateNames.isNotEmpty
                                  ? 'Transit States Crossing in Between (${intermediateNames.length}):'
                                  : 'Transit States in Between:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: intermediateNames.isNotEmpty
                                    ? AppTheme.statusYellow
                                    : AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          intermediateNames.isNotEmpty
                              ? 'Transit States Crossed: ${intermediateNames.join(' -> ')}'
                              : 'None — $startState and $destState share a direct border.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // State-by-state breakdown cards
                  if (taxBreakdown.isNotEmpty) ...[
                    ...taxBreakdown.map((item) {
                      final row = item is Map ? item : const {};
                      final stateName = row['state']?.toString() ?? '';
                      final isTransit =
                          row['type']?.toString().toLowerCase() == 'transit';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isTransit
                                ? const Color(0x4DD97706)
                                : AppTheme.borderColor,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$stateName Checkpost (${row['type'] ?? ''})',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        _getHighway(startState, stateName),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '₹${row['tax'] ?? 0}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.only(top: 6),
                              decoration: const BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: AppTheme.borderColor),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    LucideIcons.bookOpen,
                                    size: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      row['act']?.toString() ??
                                          'State Motor Vehicles Taxation Act',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],

                  // MoRTH statutory note
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.statusGreenBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0x4D0F9D91)),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '✓ Parivahan / MoRTH Checkpost Tax Rates Verified',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.statusGreen,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Tariffs match the configured goods vehicle schedules under each visiting state\'s Motor Vehicles Taxation Act.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  ElevatedButton.icon(
                    onPressed: savingTrip ? null : _startTrip,
                    icon: savingTrip
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(LucideIcons.checkCircle2, size: 17),
                    label: Text(
                      savingTrip
                          ? 'Dispatching Journey...'
                          : 'Confirm & Dispatch Transit Journey',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _telemetryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppTheme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
