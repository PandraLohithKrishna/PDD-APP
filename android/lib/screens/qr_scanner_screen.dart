import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class QRScannerScreen extends StatefulWidget {
  final String vehicleNo;

  const QRScannerScreen({super.key, required this.vehicleNo});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen> {
  bool isInspectorMode = false;
  Map<String, dynamic>? myCompliance;
  List<dynamic> myDocs = [];
  bool isLoadingMyData = true;
  String? myError;

  // Inspector States
  String? inspectedVehicle;
  Map<String, dynamic>? inspectionData;
  List<dynamic> inspectionDocs = [];
  bool isInspecting = false;
  bool isCleared = false;
  List<dynamic> availableVehicles = [];

  // Driver Association Check States (simulated against DB driver record)
  String selectedDriverPerson = '';
  bool isVerifyingFace = false;
  Map<String, dynamic>? faceVerificationResult;

  @override
  void initState() {
    super.initState();
    _fetchMyData();
    _fetchAvailableVehicles();
  }

  Future<void> _fetchMyData() async {
    setState(() {
      isLoadingMyData = true;
      myError = null;
    });
    final compRes = await ApiService.getCompliance(widget.vehicleNo);
    final docRes = await ApiService.getDocuments(widget.vehicleNo);
    if (mounted) {
      setState(() {
        if (compRes['status'] == 'success') {
          myCompliance = compRes;
          myDocs = docRes['documents'] ?? [];
        } else {
          myCompliance = null;
          myError = compRes['message']?.toString() ?? 'Failed to load clearance pass.';
        }
        isLoadingMyData = false;
      });
    }
  }

  Future<void> _issueFreshQrPass() async {
    final res = await ApiService.issueQrPass(widget.vehicleNo);
    if (!mounted) return;
    if (res['status'] == 'success' && res['pass_token'] != null) {
      setState(() {
        myCompliance = {
          ...?myCompliance,
          'pass_token': res['pass_token'],
        };
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Issued fresh single-use QR pass (5-min expiry).'),
          backgroundColor: AppTheme.statusGreen,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message']?.toString() ?? 'Could not issue QR pass.'),
          backgroundColor: AppTheme.statusRed,
        ),
      );
    }
  }

  Future<void> _fetchAvailableVehicles() async {
    final res = await ApiService.getVehicles();
    if (mounted && res['status'] == 'success') {
      setState(() {
        availableVehicles = res['vehicles'] ?? [];
        if (availableVehicles.isNotEmpty) {
          selectedDriverPerson = availableVehicles.first['driver_name']?.toString() ?? '';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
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
                    Text('BorderPass Clearance', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
                    Text('Checkpost Pass & Officer Terminal', style: TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w500, fontSize: 12)),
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
                      Icon(LucideIcons.qrCode, size: 14, color: AppTheme.primary),
                      SizedBox(width: 4),
                      Text('Transit QR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Mode Toggle
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => isInspectorMode = false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !isInspectorMode ? AppTheme.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.user, size: 16, color: !isInspectorMode ? Colors.white : AppTheme.textSecondary),
                            const SizedBox(width: 6),
                            Text(
                              'Driver B-Pass Card',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: !isInspectorMode ? Colors.white : AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => isInspectorMode = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isInspectorMode ? AppTheme.slate800 : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.shieldCheck, size: 16, color: isInspectorMode ? Colors.white : AppTheme.textSecondary),
                            const SizedBox(width: 6),
                            Text(
                              'Inspector Plaza',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: isInspectorMode ? Colors.white : AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            if (!isInspectorMode)
              _buildDriverPass()
            else
              _buildInspectorTerminal(),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _buildDriverPass() {
    if (isLoadingMyData) {
      return const Center(child: CircularProgressIndicator());
    }

    if (myError != null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Column(
          children: [
            const Icon(LucideIcons.alertCircle, color: AppTheme.statusRed, size: 32),
            const SizedBox(height: 8),
            Text(myError!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textSecondary)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _fetchMyData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final isClear = myCompliance?['compliance_status'] == 'valid';
    final qrPayload = json.encode({
      "vehicleNo": widget.vehicleNo,
      "status": isClear ? "valid" : "action_needed",
      "driver": myCompliance?['driver_name'] ?? 'Driver',
      if (myCompliance?['pass_token'] != null)
        "passToken": myCompliance!['pass_token'],
      "issuedAt": DateTime.now().toIso8601String()
    });

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.borderColor),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Column(
        children: [
          // National Header
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [AppTheme.slate800, Color(0xFF1E293B)]),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.shieldCheck, color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'NATIONAL HIGHWAYS TRANSIT PASS',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.8),
                    ),
                  ],
                ),
                Text('SECURE', style: TextStyle(color: Color(0xFF34D399), fontSize: 10, fontWeight: FontWeight.w900)),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                // Vehicle Plate
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF08A),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCA8A04), width: 1.5),
                  ),
                  child: Text(
                    widget.vehicleNo,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: 2, color: Colors.black),
                  ),
                ),
                const SizedBox(height: 18),

                // Neutral Black & White QR Code (Clearance color is generated on Officer's device)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderColor),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
                  ),
                  child: QrImageView(
                    data: qrPayload,
                    version: QrVersions.auto,
                    size: 180.0,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Single-use online pass (5-min expiry). Offline verification cannot prevent replay without server sync.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _issueFreshQrPass,
                  icon: const Icon(LucideIcons.refreshCw, size: 14),
                  label: const Text('Issue Fresh Single-Use QR', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(height: 20),

                // Verified Document Checklist
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('COMPLIANCE CHECKLIST', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
                      const SizedBox(height: 12),
                      if (myDocs.isEmpty)
                        const Text(
                          'No compliance certificates returned from server yet.',
                          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        )
                      else
                        ...myDocs.map((d) {
                          final bool valid = d['status'] == 'valid';
                          final docLabel = (d['status'] ?? 'invalid').toString().toUpperCase();
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      valid ? LucideIcons.checkCircle2 : LucideIcons.alertTriangle,
                                      size: 14,
                                      color: valid ? AppTheme.statusGreen : const Color(0xFFD97706),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      (d['name'] ?? d['type'] ?? 'Document').toString().replaceAll('_', ' '),
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                  ],
                                ),
                                Text(
                                  docLabel,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    color: valid ? AppTheme.statusGreen : const Color(0xFFD97706),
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
        ],
      ),
    );
  }

  Widget _buildInspectorTerminal() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Camera Viewfinder Plaque
        Container(
          height: 220,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                MobileScanner(
                  onDetect: (capture) {
                    final List<Barcode> barcodes = capture.barcodes;
                    if (barcodes.isNotEmpty && !isInspecting) {
                      final raw = barcodes.first.rawValue ?? '';
                      final verifyMatch = RegExp(r'/verify/([^/?#]+)', caseSensitive: false).firstMatch(raw);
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
                      border: Border.all(color: const Color(0xFF34D399), width: 2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 12, left: 16, right: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8)),
                    child: const Text(
                      'Checkpoint Scanner Active • Aim at B-Pass QR',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Quick Vehicle Simulator
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('OR SELECT INCOMING VEHICLE (SIMULATOR)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: availableVehicles.map<Widget>((v) {
                  final String no = v['vehicle_no'] ?? '';
                  final bool isSelected = inspectedVehicle == no;
                  return ChoiceChip(
                    label: Text(no, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: isSelected ? Colors.white : AppTheme.slate800)),
                    selected: isSelected,
                    selectedColor: AppTheme.primary,
                    backgroundColor: AppTheme.background,
                    onSelected: (_) => _inspectVehicle(no),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Inspection Dossier
        if (isInspecting)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (inspectionData != null)
          _buildInspectionDossier(),
      ],
    );
  }

  Widget _buildInspectionDossier() {
    if (inspectionData?['status'] == 'error') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFDC2626), width: 1.5),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.shieldAlert, color: AppTheme.statusRed, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                inspectionData?['message']?.toString() ?? 'Verification denied.',
                style: const TextStyle(color: AppTheme.statusRed, fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    final String rawStatus = (inspectionData?['compliance_status'] ?? 'invalid').toString();
    final bool faceError = faceVerificationResult?['status'] == 'error';
    final bool faceSuccess = faceVerificationResult?['status'] == 'success';

    final bool hasExpired = faceError ||
        rawStatus == 'invalid' ||
        rawStatus == 'expired' ||
        inspectionDocs.isEmpty ||
        inspectionDocs.any((d) => d['status'] == 'expired' || d['status'] == 'invalid');
    final bool hasExpiring = !hasExpired &&
        (rawStatus == 'expiring' || inspectionDocs.any((d) => d['status'] == 'expiring'));

    final Color officerBorderColor = hasExpired
        ? const Color(0xFFDC2626)
        : (hasExpiring ? const Color(0xFFEAB308) : const Color(0xFF16A34A));
    final Color officerModuleColor = hasExpired
        ? const Color(0xFFDC2626)
        : (hasExpiring ? const Color(0xFFA16207) : const Color(0xFF15803D));
    final Color officerBg = hasExpired
        ? const Color(0xFFFEE2E2)
        : (hasExpiring ? const Color(0xFFFEF9C3) : const Color(0xFFDCFCE7));
    final String officerTitle = faceError
        ? 'RED SIGNAL • UNAUTHORIZED DRIVER'
        : (hasExpired
            ? 'RED SIGNAL • STOP & INSPECT'
            : (hasExpiring ? 'YELLOW SIGNAL • EXPIRING SOON' : 'GREEN SIGNAL • WAVE THROUGH'));
    final String officerAction = faceError
        ? 'HOLD VEHICLE (DRIVER MISMATCH)'
        : (hasExpired
            ? 'EXPIRED OR MISSING CERTIFICATES'
            : (hasExpiring ? 'CAUTION PASS • RENEWAL DUE' : 'ALL VALID • ZERO WAIT CLEARANCE'));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: officerBorderColor, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Officer-Generated Green / Yellow / Red Checkpost Verdict Banner
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: officerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: officerBorderColor, width: 1.5),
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
                    data: json.encode({"vehicleNo": inspectedVehicle ?? '', "signal": hasExpired ? "RED" : (hasExpiring ? "YELLOW" : "GREEN")}),
                    version: QrVersions.auto,
                    size: 54.0,
                    backgroundColor: Colors.white,
                    eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: officerModuleColor),
                    dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: officerModuleColor),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(officerTitle, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: officerModuleColor)),
                      const SizedBox(height: 2),
                      Text(officerAction, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppTheme.textPrimary)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                inspectedVehicle ?? '',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.slate800),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: officerBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  hasExpired ? 'RED • STOP' : (hasExpiring ? 'YELLOW • SOON' : 'GREEN CHANNEL'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: officerModuleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Driver: ${inspectionData?['driver_name'] ?? 'Driver'} • Phone: ${inspectionData?['driver_phone'] ?? '---'}',
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          const Divider(height: 24),

          // Biometric Face Cross-Check Container
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: faceError ? AppTheme.statusRed : (faceSuccess ? AppTheme.statusGreen : AppTheme.borderColor),
                width: (faceError || faceSuccess) ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.userCheck, size: 16, color: faceError ? AppTheme.statusRed : (faceSuccess ? AppTheme.statusGreen : AppTheme.primary)),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'Driver Association Check (Simulated)',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: faceError ? const Color(0xFFFEE2E2) : (faceSuccess ? const Color(0xFFD1FAE5) : const Color(0xFFEEF2FF)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        faceError ? 'MISMATCH' : (faceSuccess ? 'MATCHED' : 'DEMO CHECK'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: faceError ? AppTheme.statusRed : (faceSuccess ? AppTheme.statusGreen : AppTheme.primary),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Checks driver-to-vehicle database assignment only (no biometric camera verification).',
                  style: TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 8),
                const Text('SELECT DRIVER RECORD (DEMO CHECK):', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.textSecondary)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: availableVehicles.any((v) => (v['driver_name'] ?? '').toString().toLowerCase() == selectedDriverPerson.toLowerCase())
                          ? availableVehicles.firstWhere((v) => (v['driver_name'] ?? '').toString().toLowerCase() == selectedDriverPerson.toLowerCase())['driver_name']
                          : (availableVehicles.isNotEmpty ? availableVehicles.first['driver_name'] : selectedDriverPerson),
                      items: availableVehicles.map<DropdownMenuItem<String>>((v) {
                        final dName = v['driver_name'] ?? 'Driver';
                        final vNo = v['vehicle_no'] ?? '';
                        return DropdownMenuItem<String>(
                          value: dName,
                          child: Text('$dName (Registered for $vNo)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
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
                  ),
                ),
                const SizedBox(height: 10),
                if (isVerifyingFace)
                  const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 8), child: CircularProgressIndicator(strokeWidth: 2)))
                else if (faceVerificationResult == null)
                  ElevatedButton.icon(
                    onPressed: _performFaceVerification,
                    icon: const Icon(LucideIcons.userCheck, size: 16),
                    label: const Text('Check Driver-Vehicle Record (Demo)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 38),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                if (faceError) ...[
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(LucideIcons.shieldAlert, size: 16, color: AppTheme.statusRed),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Driver-Vehicle Mismatch', style: TextStyle(fontWeight: FontWeight.w900, color: AppTheme.statusRed, fontSize: 12)),
                              const SizedBox(height: 2),
                              Text(faceVerificationResult?['message'] ?? '', style: const TextStyle(fontSize: 11, color: Color(0xFF991B1B), fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _performFaceVerification,
                    icon: const Icon(LucideIcons.refreshCw, size: 14),
                    label: const Text('Re-Check Driver Record', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 32),
                      foregroundColor: AppTheme.statusRed,
                      side: const BorderSide(color: AppTheme.statusRed),
                    ),
                  ),
                ],
                if (faceSuccess)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF6EE7B7)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(LucideIcons.checkCircle2, size: 16, color: AppTheme.statusGreen),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Driver Assignment Matched', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF065F46), fontSize: 12)),
                              const SizedBox(height: 2),
                              Text(faceVerificationResult?['message'] ?? '', style: const TextStyle(fontSize: 11, color: Color(0xFF047857), fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          const Text('VERIFIED CREDENTIALS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
          const SizedBox(height: 8),
          ...inspectionDocs.map((d) {
            final valid = d['status'] == 'valid';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text((d['name'] ?? d['type'] ?? 'Doc').toString().replaceAll('_', ' '), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  Text(valid ? 'Valid' : 'Action Needed', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: valid ? AppTheme.statusGreen : const Color(0xFFD97706))),
                ],
              ),
            );
          }),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: (isCleared || faceError) ? null : () => setState(() => isCleared = true),
            icon: Icon(faceError ? LucideIcons.shieldAlert : LucideIcons.check, size: 18),
            label: Text(
              faceError
                  ? 'Transit Blocked - Driver Assignment Mismatch'
                  : (isCleared ? 'Transit Cleared & Authorized' : 'Approve & Clear Checkpoint Entry'),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: faceError ? AppTheme.statusRed : (isCleared ? AppTheme.statusGreen : AppTheme.primary),
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}
