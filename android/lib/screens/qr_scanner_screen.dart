import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../config/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';

class QRScannerScreen extends StatefulWidget {
  final String vehicleNo;

  const QRScannerScreen({super.key, required this.vehicleNo});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen> {
  static const List<Map<String, dynamic>> _mandatoryDocNodes = [
    {
      'label': 'Registration Certificate (RC)',
      'keywords': ['rc', 'registration']
    },
    {
      'label': 'Vehicle Insurance',
      'keywords': ['insurance']
    },
    {
      'label': 'National Permit',
      'keywords': ['permit']
    },
    {
      'label': 'Pollution Under Control (PUC)',
      'keywords': ['puc', 'pollution']
    },
    {
      'label': 'Fitness Certificate',
      'keywords': ['fitness']
    },
  ];

  Map<String, dynamic>? myCompliance;
  List<dynamic> myDocs = [];
  String _lanIp = '';
  bool isLoadingMyData = true;
  Map<String, dynamic>? myErrorResponse;
  Timer? _passRefreshTimer;

  @override
  void initState() {
    super.initState();
    _fetchMyData();
  }

  @override
  void dispose() {
    _passRefreshTimer?.cancel();
    super.dispose();
  }

  void _schedulePassRefresh(dynamic rawTtlSeconds) {
    _passRefreshTimer?.cancel();
    if (!mounted) return;
    final ttlSeconds = rawTtlSeconds is num
        ? rawTtlSeconds.toInt()
        : int.tryParse(rawTtlSeconds?.toString() ?? '') ?? 300;
    final delaySeconds = (ttlSeconds - 45).clamp(60, 255);
    _passRefreshTimer = Timer(Duration(seconds: delaySeconds), () {
      if (!mounted) return;
      _fetchMyData(silent: true);
    });
  }

  Future<void> _fetchMyData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        isLoadingMyData = true;
        myErrorResponse = null;
      });
    }
    final results = await Future.wait([
      ApiService.getCompliance(widget.vehicleNo),
      ApiService.getDocuments(widget.vehicleNo),
      ApiService.getNetworkInfo(),
    ]);
    final compRes = results[0];
    final docRes = results[1];
    final netRes = results[2];
    final discoveredLan = netRes['status'] == 'success'
        ? (netRes['lan_ip']?.toString().trim() ?? '')
        : '';
    if (!mounted) return;
    setState(() {
      if (discoveredLan.isNotEmpty && discoveredLan != '127.0.0.1') {
        _lanIp = discoveredLan;
      }
      if (compRes['status'] == 'success') {
        myCompliance = compRes;
        myDocs = docRes['documents'] ?? [];
        myErrorResponse = null;
      } else if (!silent) {
        myCompliance = null;
        myErrorResponse = compRes;
      }
      isLoadingMyData = false;
    });
    if (compRes['status'] == 'success' && compRes['pass_token'] != null) {
      _schedulePassRefresh(compRes['qr_ttl_seconds']);
    }
  }

  Map<String, dynamic>? _findMatchingDoc(List<dynamic> list, List<String> kws) {
    for (final raw in list) {
      if (raw is! Map) continue;
      final name = (raw['name'] ?? raw['type'] ?? raw['doc_type'] ?? '')
          .toString()
          .toLowerCase();
      if (kws.any((kw) => name.contains(kw))) {
        return Map<String, dynamic>.from(raw);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: RefreshIndicator(
        onRefresh: _fetchMyData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Page Header matching QRScanner.jsx lines 269-290
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Digital B-Pass & Verification',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                            letterSpacing: -0.35,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Interstate commercial freight clearance pass',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.indigo50,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppTheme.primary.withOpacity(0.25),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.shield,
                            size: 12, color: AppTheme.primary),
                        SizedBox(width: 4),
                        Text(
                          'Rule 87',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _buildDriverPass(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDriverPass() {
    if (isLoadingMyData) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child:
            Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }

    if (myErrorResponse != null) {
      return BpErrorCard(
        response: myErrorResponse,
        fallbackMessage: 'Failed to load clearance pass.',
        onRetry: _fetchMyData,
      );
    }

    final statusStr = (myCompliance?['compliance_status'] ?? 'invalid')
        .toString()
        .toLowerCase();
    final isClear = statusStr == 'valid';
    final isExpiring = statusStr == 'expiring';

    final qrPayload = ApiConfig.buildQrVerifyUrl(
      vehicleNo: widget.vehicleNo,
      passToken: myCompliance?['pass_token']?.toString(),
      lanIp: _lanIp,
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        children: [
          // Dark Ministry Pass Header matching QRScanner.jsx
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: const BoxDecoration(
              color: AppTheme.primaryDark,
              borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.building2,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MINISTRY OF ROAD TRANSPORT • INDIA',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        'DIGITAL INTERSTATE BORDER PASS',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                isClear
                    ? BpStatusBadge.valid('Cleared')
                    : isExpiring
                        ? BpStatusBadge.expiring('Caution')
                        : BpStatusBadge.expired('Action'),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                // Vehicle Plate Plaque
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF08A),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFFCA8A04),
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    widget.vehicleNo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 19,
                      fontFamily: 'monospace',
                      letterSpacing: 1.8,
                      color: AppTheme.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Driver & Category Meta Strip matching QRScanner.jsx
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'DESIGNATED DRIVER',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              myCompliance?['driver_name']?.toString() ??
                                  'Registered Driver',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'CATEGORY / CLASS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              myCompliance?['type']?.toString() ??
                                  'Heavy Wheeler',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Neutral QR code
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: QrImageView(
                    data: qrPayload,
                    version: QrVersions.auto,
                    size: 180,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: AppTheme.primaryDark,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: AppTheme.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Neutral encrypted transit QR for checkpost clearance. Single-use token refreshes automatically before expiry.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 18),

                // 5-Node Mandatory Statutory Checklist matching QRScanner.jsx
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'STATUTORY COMPLIANCE NODES (CENTRAL VAULT)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._mandatoryDocNodes.map((node) {
                        final match = _findMatchingDoc(
                          myDocs,
                          node['keywords'] as List<String>,
                        );
                        final String adminSt =
                            match?['admin_status']?.toString().toLowerCase() ??
                                '';
                        final String status =
                            match?['status']?.toString().toLowerCase() ?? '';
                        final bool unuploaded = match == null ||
                            ((match['expiry']?.toString() ?? '') ==
                                    'Not Uploaded' &&
                                (match['file_path'] == null ||
                                    match['file_path'].toString().isEmpty));

                        BpStatusBadge badge;
                        if (unuploaded) {
                          badge = BpStatusBadge.pending('Awaiting');
                        } else if (adminSt == 'rejected') {
                          badge = BpStatusBadge.expired('Rejected');
                        } else if (status == 'expired' || status == 'invalid') {
                          badge = BpStatusBadge.expired('Expired');
                        } else if (adminSt == 'pending') {
                          badge = BpStatusBadge.pending('Pending');
                        } else if (status == 'expiring') {
                          badge = BpStatusBadge.expiring('Soon');
                        } else {
                          badge = BpStatusBadge.valid('Valid');
                        }

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  node['label'].toString(),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              badge,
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
        ],
      ),
    );
  }

}
