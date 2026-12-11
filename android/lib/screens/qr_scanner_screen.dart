import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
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

  bool isInspectorMode = false;
  Map<String, dynamic>? myCompliance;
  List<dynamic> myDocs = [];
  bool isLoadingMyData = true;
  Map<String, dynamic>? myErrorResponse;

  // Inspector States
  String? inspectedVehicle;
  Map<String, dynamic>? inspectionData;
  List<dynamic> inspectionDocs = [];
  bool isInspecting = false;
  bool isCleared = false;
  List<dynamic> availableVehicles = [];

  // Simulated DB Driver Assignment Check
  String selectedDriverPerson = '';
  bool isVerifyingFace = false;
  Map<String, dynamic>? faceVerificationResult;
  Timer? _passRefreshTimer;

  @override
  void initState() {
    super.initState();
    _fetchMyData();
    _fetchAvailableVehicles();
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
      if (!mounted || isInspectorMode) return;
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
    final compRes = await ApiService.getCompliance(widget.vehicleNo);
    final docRes = await ApiService.getDocuments(widget.vehicleNo);
    if (!mounted) return;
    setState(() {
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

  Future<void> _fetchAvailableVehicles() async {
    final res = await ApiService.getVehicles();
    if (mounted && res['status'] == 'success') {
      setState(() {
        availableVehicles = res['vehicles'] ?? [];
        if (availableVehicles.isNotEmpty) {
          selectedDriverPerson =
              availableVehicles.first['driver_name']?.toString() ?? '';
        }
      });
    }
  }

  Future<void> _inspectVehicle(String vehicleNo, {String? passToken}) async {
    setState(() {
      inspectedVehicle = vehicleNo.trim().toUpperCase();
      isInspecting = true;
      isCleared = false;
      faceVerificationResult = null;
    });

    Map<String, dynamic> compRes;
    List<dynamic> docsList = const [];
    if (passToken != null && passToken.isNotEmpty) {
      compRes = await ApiService.verifyCheckpostPass(
        vehicleNo: inspectedVehicle!,
        passToken: passToken,
      );
      if (compRes['documents'] is List) {
        docsList = compRes['documents'] as List;
      }
    } else {
      compRes = await ApiService.getCompliance(inspectedVehicle!);
      final docRes = await ApiService.getDocuments(inspectedVehicle!);
      docsList = docRes['documents'] ?? [];
    }

    if (mounted) {
      setState(() {
        inspectionData = compRes;
        inspectionDocs = docsList;
        isInspecting = false;
      });
    }
  }

  Future<void> _performFaceVerification() async {
    if (inspectedVehicle == null || selectedDriverPerson.trim().isEmpty) return;
    setState(() => isVerifyingFace = true);
    final res = await ApiService.verifyDriverFace(
      scannedVehicle: inspectedVehicle!,
      scannedPerson: selectedDriverPerson,
    );
    if (mounted) {
      setState(() {
        faceVerificationResult = res;
        isVerifyingFace = false;
      });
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
                          'Interstate clearance pass & checkpost terminal',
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

              // Mode Selector Pill
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => isInspectorMode = false),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: !isInspectorMode
                                ? AppTheme.primary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                LucideIcons.fileText,
                                size: 15,
                                color: !isInspectorMode
                                    ? Colors.white
                                    : AppTheme.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Driver B-Pass Card',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    color: !isInspectorMode
                                        ? Colors.white
                                        : AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => isInspectorMode = true),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isInspectorMode
                                ? AppTheme.primaryDark
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                LucideIcons.camera,
                                size: 15,
                                color: isInspectorMode
                                    ? Colors.white
                                    : AppTheme.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Checkpost Terminal',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    color: isInspectorMode
                                        ? Colors.white
                                        : AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (!isInspectorMode)
                _buildDriverPass()
              else
                _buildInspectorTerminal(),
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

    final qrPayload = json.encode({
      'vehicleNo': widget.vehicleNo,
      if (myCompliance?['pass_token'] != null)
        'passToken': myCompliance!['pass_token'],
    });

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

  Widget _buildInspectorTerminal() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 220,
          decoration: BoxDecoration(
            color: AppTheme.primaryDark,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Stack(
              children: [
                MobileScanner(
                  onDetect: (capture) {
                    final List<Barcode> barcodes = capture.barcodes;
                    if (barcodes.isNotEmpty && !isInspecting) {
                      final raw = barcodes.first.rawValue ?? '';
                      final verifyMatch = RegExp(
                        r'/verify/([^/?#]+)',
                        caseSensitive: false,
                      ).firstMatch(raw);
                      if (verifyMatch != null && verifyMatch.group(1) != null) {
                        final uri = Uri.tryParse(raw);
                        final tokenParam = uri?.queryParameters['token'];
                        _inspectVehicle(
                          Uri.decodeComponent(verifyMatch.group(1)!),
                          passToken: tokenParam,
                        );
                        return;
                      }
                      try {
                        final parsed = json.decode(raw);
                        if (parsed is Map && parsed['vehicleNo'] != null) {
                          _inspectVehicle(
                            parsed['vehicleNo'].toString(),
                            passToken: parsed['passToken']?.toString(),
                          );
                          return;
                        }
                      } catch (_) {}
                      _inspectVehicle(raw);
                    }
                  },
                ),
                Center(
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: AppTheme.secondaryLight,
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 12,
                  left: 16,
                  right: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryDark.withOpacity(0.88),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Checkpost Camera Active • Point at Driver B-Pass QR',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'OR SELECT YOUR VEHICLE RECORD (SIMULATOR)',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              if (availableVehicles.isEmpty)
                const Text(
                  'No vehicles available for inspection.',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: availableVehicles.map<Widget>((v) {
                    final String no = v['vehicle_no']?.toString() ?? '';
                    final bool isSelected = inspectedVehicle == no;
                    return ChoiceChip(
                      label: Text(
                        no,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color:
                              isSelected ? Colors.white : AppTheme.textPrimary,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: AppTheme.primary,
                      backgroundColor: AppTheme.surfaceSubtle,
                      onSelected: (_) => _inspectVehicle(no),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (isInspecting)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(
                child: CircularProgressIndicator(color: AppTheme.primary)),
          )
        else if (inspectionData != null)
          _buildInspectionDossier(),
      ],
    );
  }

  Widget _buildInspectionDossier() {
    if (inspectionData?['status'] == 'error') {
      return BpErrorCard(
        response: inspectionData,
        fallbackMessage: 'Checkpost verification denied.',
      );
    }

    final String rawStatus =
        (inspectionData?['compliance_status'] ?? 'invalid').toString();
    final bool faceError = faceVerificationResult?['status'] == 'error';
    final bool faceSuccess = faceVerificationResult?['status'] == 'success';

    final bool hasExpired = faceError ||
        rawStatus == 'invalid' ||
        rawStatus == 'expired' ||
        inspectionDocs.isEmpty ||
        inspectionDocs.any(
          (d) =>
              d['status'] == 'expired' ||
              d['status'] == 'invalid' ||
              d['admin_status'] == 'rejected',
        );
    final bool hasExpiring = !hasExpired &&
        (rawStatus == 'expiring' ||
            inspectionDocs.any((d) => d['status'] == 'expiring'));

    final Color officerBorderColor = hasExpired
        ? AppTheme.statusRed
        : (hasExpiring ? AppTheme.statusYellow : AppTheme.statusGreen);
    final Color officerBg = hasExpired
        ? AppTheme.statusRedBg
        : (hasExpiring ? AppTheme.statusYellowBg : AppTheme.statusGreenBg);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: officerBorderColor, width: 1.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: officerBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: officerBorderColor),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: officerBorderColor),
                  ),
                  child: QrImageView(
                    data: json.encode({
                      'vehicleNo': inspectedVehicle ?? '',
                      'signal': hasExpired
                          ? 'RED'
                          : (hasExpiring ? 'YELLOW' : 'GREEN'),
                    }),
                    version: QrVersions.auto,
                    size: 52,
                    backgroundColor: Colors.white,
                    eyeStyle: QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: officerBorderColor,
                    ),
                    dataModuleStyle: QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: officerBorderColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        faceError
                            ? 'RED SIGNAL • DRIVER MISMATCH'
                            : (hasExpired
                                ? 'RED SIGNAL • STOP & INSPECT'
                                : (hasExpiring
                                    ? 'YELLOW SIGNAL • EXPIRING SOON'
                                    : 'GREEN SIGNAL • WAVE THROUGH')),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: officerBorderColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        inspectedVehicle ?? '',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        'Driver: ${inspectionData?['driver_name'] ?? 'Driver'} • ${inspectionData?['type'] ?? 'Commercial'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Honest Simulated Driver-Vehicle Record Cross-Check
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Driver Assignment Check (Simulated DB Lookup)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Verifies driver-to-vehicle database record only (no camera biometrics).',
                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 8),
                if (availableVehicles.isNotEmpty)
                  DropdownButtonFormField<String>(
                    value: availableVehicles.any(
                      (v) =>
                          (v['driver_name'] ?? '').toString().toLowerCase() ==
                          selectedDriverPerson.toLowerCase(),
                    )
                        ? availableVehicles
                            .firstWhere(
                              (v) =>
                                  (v['driver_name'] ?? '')
                                      .toString()
                                      .toLowerCase() ==
                                  selectedDriverPerson.toLowerCase(),
                            )['driver_name']
                            ?.toString()
                        : availableVehicles.first['driver_name']?.toString(),
                    items: availableVehicles.map<DropdownMenuItem<String>>((v) {
                      final dName = v['driver_name']?.toString() ?? 'Driver';
                      final vNo = v['vehicle_no']?.toString() ?? '';
                      return DropdownMenuItem<String>(
                        value: dName,
                        child: Text(
                          '$dName ($vNo)',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          selectedDriverPerson = val;
                          faceVerificationResult = null;
                        });
                      }
                    },
                  ),
                const SizedBox(height: 8),
                if (isVerifyingFace)
                  const Center(child: CircularProgressIndicator(strokeWidth: 2))
                else
                  OutlinedButton.icon(
                    onPressed: _performFaceVerification,
                    icon: const Icon(LucideIcons.userCheck, size: 15),
                    label: const Text('Run Driver Record Check (Demo)'),
                  ),
                if (faceError || faceSuccess) ...[
                  const SizedBox(height: 8),
                  Text(
                    faceVerificationResult?['message']?.toString() ?? '',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color:
                          faceError ? AppTheme.statusRed : AppTheme.statusGreen,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          const Text(
            'DOCUMENT VALIDITY VERIFICATION',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          ...inspectionDocs.map((d) {
            final valid =
                d['status'] == 'valid' && d['admin_status'] != 'rejected';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      (d['name'] ?? d['type'] ?? 'Certificate').toString(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  valid
                      ? BpStatusBadge.valid('Valid')
                      : BpStatusBadge.expired('Action Needed'),
                ],
              ),
            );
          }),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: (isCleared || faceError)
                ? null
                : () => setState(() => isCleared = true),
            style: ElevatedButton.styleFrom(
              backgroundColor: faceError
                  ? AppTheme.statusRed
                  : (isCleared ? AppTheme.statusGreen : AppTheme.primary),
              minimumSize: const Size(double.infinity, 44),
            ),
            icon: Icon(
              faceError ? LucideIcons.shieldAlert : LucideIcons.check,
              size: 17,
            ),
            label: Text(
              faceError
                  ? 'Transit Blocked — Driver Mismatch'
                  : (isCleared
                      ? 'Transit Cleared at Checkpost'
                      : 'Approve & Clear Checkpoint Entry'),
            ),
          ),
        ],
      ),
    );
  }
}
