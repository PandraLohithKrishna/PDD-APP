import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../services/secure_vault.dart';
import '../theme/app_theme.dart';

class DocumentsScreen extends StatefulWidget {
  final String vehicleNo;
  final String? userScope;

  const DocumentsScreen({
    super.key,
    required this.vehicleNo,
    this.userScope,
  });

  String get resolvedScope =>
      (userScope != null && userScope!.trim().isNotEmpty)
          ? userScope!.trim()
          : 'vehicle:${vehicleNo.trim().toUpperCase()}';

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  static const List<String> _docCategories = [
    'Vehicle RC',
    'Insurance Policy',
    'National Permit',
  ];

  bool loading = true;
  bool isOffline = false;
  String? errorMessage;
  List<Map<String, dynamic>> docs = [];

  @override
  void initState() {
    super.initState();
    _fetchDocs();
  }

  Future<void> _fetchDocs() async {
    setState(() {
      loading = true;
      errorMessage = null;
      isOffline = false;
    });

    final res = await ApiService.getDocuments(widget.vehicleNo);
    if (!mounted) return;

    if (res['status'] == 'success') {
      final rawDocs = res['documents'];
      setState(() {
        docs = rawDocs is List
            ? rawDocs
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : [];
        loading = false;
      });
    } else {
      setState(() {
        docs = [];
        isOffline = res['offline'] == true;
        errorMessage =
            res['message']?.toString() ?? 'Failed to load documents.';
        loading = false;
      });
    }
  }

  Future<void> _openUploadDialog({String? initialDocType}) async {
    final picker = ImagePicker();
    String selectedType = initialDocType != null &&
            _docCategories.contains(initialDocType)
        ? initialDocType
        : _docCategories.first;
    final docNumCtrl = TextEditingController();
    final expiryCtrl = TextEditingController();
    XFile? pickedFile;
    Uint8List? pickedBytes;
    bool extractingDates = false;
    bool uploading = false;
    String? dialogError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> pickImage(ImageSource source) async {
              final XFile? file = await picker.pickImage(
                source: source,
                imageQuality: 85,
              );
              if (file == null) return;
              final bytes = await file.readAsBytes();
              setModalState(() {
                pickedFile = file;
                pickedBytes = bytes;
                extractingDates = true;
                dialogError = null;
              });

              final dateRes = await ApiService.extractDocumentDates(
                fileBytes: bytes,
                fileName: file.name,
              );
              if (!ctx.mounted) return;
              setModalState(() {
                extractingDates = false;
                if (dateRes['status'] == 'success' &&
                    dateRes['toDate'] != null &&
                    dateRes['toDate'].toString().isNotEmpty) {
                  expiryCtrl.text = dateRes['toDate'].toString();
                }
              });
            }

            Future<void> pickExpiryDate() async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: ctx,
                initialDate: now.add(const Duration(days: 180)),
                firstDate: DateTime(2015),
                lastDate: DateTime(2040),
              );
              if (picked != null) {
                final mm = picked.month.toString().padLeft(2, '0');
                final dd = picked.day.toString().padLeft(2, '0');
                setModalState(() {
                  expiryCtrl.text = '${picked.year}-$mm-$dd';
                  dialogError = null;
                });
              }
            }

            Future<void> submitUpload() async {
              if (pickedBytes == null || pickedFile == null) {
                setModalState(() =>
                    dialogError = 'Please select or capture a certificate image first.');
                return;
              }
              if (expiryCtrl.text.trim().isEmpty) {
                setModalState(() =>
                    dialogError = 'Please enter or select the certificate expiry date (YYYY-MM-DD).');
                return;
              }

              setModalState(() {
                uploading = true;
                dialogError = null;
              });

              final uploadRes = await ApiService.uploadDocument(
                vehicleNo: widget.vehicleNo,
                docType: selectedType,
                expiryDate: expiryCtrl.text.trim(),
                documentNumber: docNumCtrl.text.trim(),
                fileBytes: pickedBytes,
                fileName: pickedFile!.name,
              );

              if (!ctx.mounted) return;
              setModalState(() => uploading = false);

              if (uploadRes['status'] == 'success') {
                Navigator.of(ctx).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '$selectedType uploaded (${uploadRes['adminStatus'] ?? 'pending'} review).',
                    ),
                    backgroundColor: AppTheme.statusGreen,
                  ),
                );
                await _fetchDocs();
              } else {
                setModalState(() {
                  dialogError = uploadRes['message']?.toString() ??
                      'Document upload failed.';
                });
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Upload Certificate',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Vehicle: ${widget.vehicleNo} • Enters Pending Review until RTO approval',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: selectedType,
                      decoration: InputDecoration(
                        labelText: 'Document Type',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: _docCategories
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: uploading
                          ? null
                          : (val) {
                              if (val != null) {
                                setModalState(() => selectedType = val);
                              }
                            },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: docNumCtrl,
                      enabled: !uploading,
                      decoration: InputDecoration(
                        labelText: 'Certificate Number (optional)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: uploading
                                ? null
                                : () => pickImage(ImageSource.gallery),
                            icon: const Icon(LucideIcons.image, size: 16),
                            label: const Text('Gallery'),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: uploading
                                ? null
                                : () => pickImage(ImageSource.camera),
                            icon: const Icon(LucideIcons.camera, size: 16),
                            label: const Text('Camera'),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (pickedFile != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.slate100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.fileCheck,
                              size: 16,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${pickedFile!.name} (${(pickedBytes!.length / 1024).toStringAsFixed(1)} KB)',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (extractingDates)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: expiryCtrl,
                      readOnly: true,
                      onTap: uploading ? null : pickExpiryDate,
                      decoration: InputDecoration(
                        labelText: 'Expiry Date (YYYY-MM-DD)',
                        suffixIcon: IconButton(
                          icon: const Icon(LucideIcons.calendar, size: 18),
                          onPressed: uploading ? null : pickExpiryDate,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        dialogError!,
                        style: const TextStyle(
                          color: AppTheme.statusRed,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: uploading ? null : submitUpload,
                      icon: uploading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.upload, size: 18),
                      label: Text(
                        uploading ? 'Uploading to Server...' : 'Submit Certificate',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    docNumCtrl.dispose();
    expiryCtrl.dispose();
  }

  Future<void> _viewDocumentFile(Map<String, dynamic> doc) async {
    final docId = doc['id'];
    if (docId == null) return;
    final scope = widget.resolvedScope;
    final cacheKey = 'doc_${widget.vehicleNo}_$docId';

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final res = await ApiService.getDocumentFileBytes(docId);
    Uint8List? bytes;
    String contentType = '';
    bool fromEncryptedCache = false;

    if (res['status'] == 'success') {
      bytes = decodeDocumentBytes(res['bytes']);
      contentType = res['contentType']?.toString().toLowerCase() ?? '';
      if (bytes != null && bytes.isNotEmpty) {
        await SecureVault.cacheDocumentBytes(
          userScope: scope,
          docId: cacheKey,
          bytes: bytes,
        );
      }
    } else if (res['offline'] == true) {
      bytes = await SecureVault.readCachedDocumentBytes(
        userScope: scope,
        docId: cacheKey,
      );
      fromEncryptedCache = bytes != null && bytes.isNotEmpty;
    }

    if (!mounted) return;
    Navigator.of(context).pop();

    if (bytes != null && bytes.isNotEmpty) {
      final isPdf = contentType.contains('pdf') ||
          (doc['file_path']?.toString().toLowerCase().endsWith('.pdf') ?? false);

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(doc['name']?.toString() ?? 'Certificate File'),
          content: isPdf
              ? Text(
                  'PDF document (${(bytes!.length / 1024).toStringAsFixed(1)} KB)${fromEncryptedCache ? ' [Keystore Encrypted Cache]' : ''}.\nFile reference: ${doc['file_path']}',
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Image.memory(bytes!, fit: BoxFit.contain),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Could not open document file.',
          ),
          backgroundColor: AppTheme.statusRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: RefreshIndicator(
        onRefresh: _fetchDocs,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Document Locker',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        'Statutory records for ${widget.vehicleNo}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _openUploadDialog(),
                    icon: const Icon(LucideIcons.upload, size: 16),
                    label: const Text('Upload'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Regulatory Notice Banner (honest, matches web)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.indigo50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.primary.withOpacity(0.22),
                  ),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      LucideIcons.shieldAlert,
                      size: 18,
                      color: AppTheme.primary,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Uploaded certificates enter Pending Review until verified by an authorized RTO Admin officer.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textPrimary,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                )
              else if (errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        isOffline ? LucideIcons.wifiOff : LucideIcons.alertTriangle,
                        color: AppTheme.statusRed,
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _fetchDocs,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else if (docs.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: const Center(
                    child: Text(
                      'No certificates found for this vehicle. Tap Upload to add RC, Insurance, or Permit.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                )
              else
                ...docs.map((doc) => _buildDocCard(doc)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDocCard(Map<String, dynamic> doc) {
    final docName = doc['name']?.toString() ?? 'Certificate';
    final status = doc['status']?.toString().toLowerCase() ?? 'invalid';
    final adminStatus =
        doc['admin_status']?.toString().toLowerCase() ?? 'pending';
    final rejectionReason = doc['rejection_reason']?.toString();
    final expiry = doc['expiry']?.toString() ?? 'Not Uploaded';
    final docNum = doc['document_number']?.toString();
    final hasFile =
        doc['file_path'] != null && doc['file_path'].toString().trim().isNotEmpty;

    final Color statusColor = status == 'valid'
        ? AppTheme.statusGreen
        : status == 'expiring'
            ? AppTheme.statusYellow
            : AppTheme.statusRed;

    final Color adminColor = adminStatus == 'approved'
        ? AppTheme.statusGreen
        : adminStatus == 'rejected'
            ? AppTheme.statusRed
            : AppTheme.statusYellow;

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
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(LucideIcons.fileText, size: 20, color: statusColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      docName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'Expiry: $expiry',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (docNum != null && docNum.isNotEmpty)
                      Text(
                        'No: $docNum',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: adminColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  adminStatus == 'approved'
                      ? 'RTO Approved'
                      : adminStatus == 'rejected'
                          ? 'RTO Rejected'
                          : 'Pending RTO Review',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: adminColor,
                  ),
                ),
              ),
              Row(
                children: [
                  if (hasFile)
                    TextButton.icon(
                      onPressed: () => _viewDocumentFile(doc),
                      icon: const Icon(LucideIcons.eye, size: 15),
                      label: const Text('View File'),
                    ),
                  TextButton.icon(
                    onPressed: () => _openUploadDialog(initialDocType: docName),
                    icon: const Icon(LucideIcons.upload, size: 15),
                    label: Text(hasFile ? 'Replace' : 'Upload'),
                  ),
                ],
              ),
            ],
          ),
          if (adminStatus == 'rejected' &&
              rejectionReason != null &&
              rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Rejection reason: $rejectionReason',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.statusRed,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
