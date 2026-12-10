import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class RoutePlannerScreen extends StatefulWidget {
  final String activeVehicle;

  const RoutePlannerScreen({Key? key, required this.activeVehicle}) : super(key: key);

  @override
  State<RoutePlannerScreen> createState() => _RoutePlannerScreenState();
}

class _RoutePlannerScreenState extends State<RoutePlannerScreen> {
  String start = 'Maharashtra';
  String destination = 'Gujarat';
  
  bool isLoading = false;
  bool isStartingJourney = false;
  Map<String, dynamic>? routeData;

  final List<String> statesList = [
    'Andhra Pradesh', 'Assam', 'Bihar', 'Chhattisgarh', 'Goa',
    'Gujarat', 'Haryana', 'Himachal Pradesh', 'Jharkhand', 'Karnataka',
    'Kerala', 'Madhya Pradesh', 'Maharashtra', 'Odisha', 'Punjab',
    'Rajasthan', 'Tamil Nadu', 'Telangana', 'Uttar Pradesh', 'West Bengal'
  ];

  @override
  void initState() {
    super.initState();
    _analyzeRoute();
  }

  Future<void> _analyzeRoute() async {
    setState(() => isLoading = true);
    final res = await ApiService.analyzeRoute(start, destination, widget.activeVehicle);
    if (mounted) {
      setState(() {
        routeData = res;
        isLoading = false;
      });
    }
  }

  Future<void> _startJourney() async {
    setState(() => isStartingJourney = true);
    final res = await ApiService.startTrip(widget.activeVehicle, start, destination);
    if (mounted) {
      setState(() => isStartingJourney = false);
      if (res['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Interstate journey logged for ${widget.activeVehicle}!'),
            backgroundColor: AppTheme.statusGreen,
          )
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to log journey.'), backgroundColor: AppTheme.statusRed)
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgColor,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Page Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Route Tax Planner', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppTheme.primaryDark)),
                    Text('Interstate corridor tax computation', style: TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w600)),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: const Row(
                    children: [
                      Icon(LucideIcons.navigation, size: 14, color: AppTheme.primary),
                      SizedBox(width: 4),
                      Text('GPS Active', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Selectors Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.borderColor),
                boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))],
              ),
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    value: start,
                    decoration: const InputDecoration(
                      labelText: 'Origin State',
                      prefixIcon: Icon(LucideIcons.mapPin, color: AppTheme.primary),
                      border: OutlineInputBorder(),
                    ),
                    items: statesList.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => start = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: destination,
                    decoration: const InputDecoration(
                      labelText: 'Destination State',
                      prefixIcon: Icon(LucideIcons.flag, color: Color(0xFFD97706)),
                      border: OutlineInputBorder(),
                    ),
                    items: statesList.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => destination = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: isLoading ? null : _analyzeRoute,
                    icon: const Icon(LucideIcons.search, size: 18),
                    label: Text(isLoading ? 'Analyzing Corridor...' : 'Calculate State Taxes', style: const TextStyle(fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 50),
                      shape: RoundedRectangle.circular(12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            if (routeData != null && routeData!['status'] == 'success')
              ..._buildResults()
            else if (routeData != null && routeData!['status'] == 'error')
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(12)),
                child: const Center(
                  child: Text('No direct highway route found for selected states.', style: TextStyle(color: AppTheme.statusRed, fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildResults() {
    final route = routeData!['route'] ?? {};
    final states = (route['states'] as List<dynamic>?) ?? [];
    final totalTax = route['totalEstimatedTax'] ?? '₹0';
    final distance = route['distance'] ?? '---';
    final duration = route['duration'] ?? '---';

    return [
      // Summary Card
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [AppTheme.primaryDark, Color(0xFF1E293B)]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 15, offset: Offset(0, 6))],
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TOTAL INTERSTATE TAX', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800)),
                    SizedBox(height: 4),
                    Text('Estimated Transit Fee', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                  ],
                ),
                Text(
                  totalTax,
                  style: const TextStyle(color: Color(0xFF34D399), fontSize: 26, fontWeight: FontWeight.w900),
                ),
              ],
            ),
            const Divider(color: Colors.white24, height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.compass, size: 16, color: Colors.white70),
                    const SizedBox(width: 6),
                    Text(distance, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                  ],
                ),
                Row(
                  children: [
                    const Icon(LucideIcons.clock, size: 16, color: Colors.white70),
                    const SizedBox(width: 6),
                    Text(duration, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),

      // Start Journey Action
      ElevatedButton.icon(
        onPressed: isStartingJourney ? null : _startJourney,
        icon: const Icon(LucideIcons.playCircle, size: 20),
        label: Text(isStartingJourney ? 'Starting Trip...' : 'Start Interstate Journey', style: const TextStyle(fontWeight: FontWeight.w900)),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.statusGreen,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 48),
          shape: RoundedRectangle.circular(12),
        ),
      ),
      const SizedBox(height: 24),

      const Text('Corridor State Breakdown', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryDark)),
      const SizedBox(height: 12),

      ...states.map((st) {
        final String name = st['name'] ?? '';
        final String type = st['type'] ?? 'Transit';
        final String tax = st['tax'] ?? '₹0';
        final String status = st['status'] ?? 'yellow';

        Color badgeColor = const Color(0xFFD97706);
        Color badgeBg = const Color(0xFFFEF3C7);
        if (status == 'green') {
          badgeColor = AppTheme.statusGreen;
          badgeBg = const Color(0xFFD1FAE5);
        } else if (status == 'red') {
          badgeColor = AppTheme.statusRed;
          badgeBg = const Color(0xFFFEE2E2);
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(10)),
                child: Icon(
                  type.contains('Origin') ? LucideIcons.mapPin : (type.contains('Destination') ? LucideIcons.flag : LucideIcons.navigation),
                  size: 20,
                  color: badgeColor,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(type, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: badgeColor)),
                  ],
                ),
              ),
              Text(
                tax,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: status == 'green' ? AppTheme.statusGreen : AppTheme.primaryDark,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      const SizedBox(height: 80),
    ];
  }
}
