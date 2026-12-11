import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../services/document_io_service.dart';
import '../services/secure_vault.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';

class DocumentsScreen extends StatefulWidget {
  final String vehicleNo;
  final String? userScope;
  final VoidCallback? onSessionExpired;

  const DocumentsScreen({
    super.key,
    required this.vehicleNo,
    this.userScope,
    this.onSessionExpired,
  });

  static const List<String> supportedCategories = [
    'Vehicle RC',
    'Insurance Policy',
    'National Permit',
    'Pollution Under Control (PUC)',
    'Fitness Certificate',
  ];

  String get resolvedScope =>
      (userScope != null && userScope!.trim().isNotEmpty)
          ? userScope!.trim()
          : 'vehicle:${vehicleNo.trim().toUpperCase()}';

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  bool loading = true;
  bool usingOfflineMetadata = false;
  Map<String, dynamic>? errorResponse;
  List<Map<String, dynamic>> docs = [];

  @override
  void initState() {
    super.initState();
    _fetchDocs();
  }

  Future<void> _fetchDocs() async {
    setState(() {
      loading = true;
      usingOfflineMetadata = false;
      errorResponse = null;
    });

    final res = await ApiService.getDocuments(widget.vehicleNo);
    if (!mounted) return;

    if (res['status'] == 'success') {
      final rawDocs = res['documents'];
      final parsedDocs = rawDocs is List
          ? rawDocs
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      await SecureVault.saveDocumentMetadata(
        userScope: widget.resolvedScope,
        vehicleNo: widget.vehicleNo,
        documents: parsedDocs,
      );
      if (!mounted) return;
      setState(() {
        docs = parsedDocs;
        usingOfflineMetadata = false;
        loading = false;
      });
    } else if (res['offline'] == true) {
      final cachedDocs = await SecureVault.readDocumentMetadata(
        userScope: widget.resolvedScope,
        vehicleNo: widget.vehicleNo,
      );
      if (!mounted) return;
      if (cachedDocs != null && cachedDocs.isNotEmpty) {
        setState(() {
          docs = cachedDocs;
          usingOfflineMetadata = true;
          errorResponse = null;
          loading = false;
        });
      } else {
        setState(() {
          docs = [];
          usingOfflineMetadata = false;
          errorResponse = res;
          loading = false;
        });
      }
    } else {
      setState(() {
        docs = [];
        usingOfflineMetadata = false;
        errorResponse = res;
        loading = false;
      });
    }
  }

  Map<String, dynamic>? _findMatchingDoc(String categoryName) {
    final lowerCat = categoryName.toLowerCase();
    final firstToken = lowerCat.split(' ').first;
    for (final doc in docs) {
      final name = (doc['name'] ?? doc['type'] ?? '').toString().toLowerCase();
      if (name == lowerCat ||
          name.contains(lowerCat) ||
          (firstToken.length >= 2 && name.contains(firstToken))) {
        return doc;
      }
    }
    return null;
  }

  Future<void> _openUploadDialog({String? initialDocType}) async {
    final picker = ImagePicker();
    String selectedType = initialDocType != null &&
            DocumentsScreen.supportedCategories.contains(initialDocType)
        ? initialDocType
        : DocumentsScreen.supportedCategories.first;
    final docNumCtrl = TextEditingController();
    final expiryCtrl = TextEditingController();
    String? pickedFileName;
    String pickedMimeType = '';
    bool pickedIsPdf = false;
    Uint8List? pickedBytes;
    String? extractedFromDate;
    bool extractingDates = false;
    bool uploading = false;
    String? extractionNote;
    bool extractionSuccess = false;
    String? dialogError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> handleSelectedBytes({
              required String fileName,
              required Uint8List bytes,
              required String mimeType,
              required bool isPdf,
            }) async {
              setModalState(() {
                pickedFileName = fileName;
                pickedMimeType = mimeType;
                pickedIsPdf = isPdf;
                pickedBytes = bytes;
                dialogError = null;
                extractionSuccess = false;
              });

              if (!isPdf) {
                setModalState(() {
                  extractingDates = false;
                  extractionNote =
                      'Image selected: automatic date extraction supports digital text PDFs only. Please enter the expiry date manually below.';
                });
                return;
              }

              setModalState(() {
                extractingDates = true;
                extractionNote = 'Scanning digital PDF for expiry dates...';
              });

              final dateRes = await ApiService.extractDocumentDates(
                fileBytes: bytes,
                fileName: fileName,
              );
              if (!ctx.mounted) return;
              final extractedExpiry =
                  dateRes['toDate']?.toString().trim() ?? '';
              final foundFrom = dateRes['fromDate']?.toString().trim() ?? '';
              setModalState(() {
                extractingDates = false;
                if (foundFrom.isNotEmpty) {
                  extractedFromDate = foundFrom;
                }
                if (dateRes['status'] == 'success' &&
                    extractedExpiry.isNotEmpty) {
                  expiryCtrl.text = extractedExpiry;
                  extractionSuccess = true;
                  extractionNote =
                      'Extracted expiry date ($extractedExpiry) from PDF. Verify before submitting.';
                } else {
                  extractionSuccess = false;
                  extractionNote = dateRes['message']?.toString() ??
                      'No selectable expiry date found in PDF. Please enter the expiry date manually.';
                }
              });
            }

            Future<void> pickPdfOrDocument() async {
              try {
                final picked = await DocumentIoService.pickDocumentFile();
                if (picked == null) return;
                await handleSelectedBytes(
                  fileName: picked.name,
                  bytes: picked.bytes,
                  mimeType: picked.mimeType,
                  isPdf: picked.isPdf,
                );
              } catch (e) {
                if (!ctx.mounted) return;
                setModalState(
                    () => dialogError = 'Could not read selected file: $e');
              }
            }

            Future<void> pickImage(ImageSource source) async {
              final XFile? file = await picker.pickImage(
                source: source,
                imageQuality: 85,
              );
              if (file == null) return;
              final bytes = await file.readAsBytes();
              final lowerName = file.name.toLowerCase();
              await handleSelectedBytes(
                fileName: file.name,
                bytes: bytes,
                mimeType:
                    lowerName.endsWith('.png') ? 'image/png' : 'image/jpeg',
                isPdf: lowerName.endsWith('.pdf'),
              );
            }

            Future<void> pickExpiryDate() async {
              final now = DateTime.now();
              final parsedCurrent = DateTime.tryParse(expiryCtrl.text.trim());
              final picked = await showDatePicker(
                context: ctx,
                initialDate:
                    parsedCurrent ?? now.add(const Duration(days: 180)),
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
              if (pickedBytes == null || pickedFileName == null) {
                setModalState(
                  () => dialogError =
                      'Please attach a PDF certificate or photo first.',
                );
                return;
              }
              if (expiryCtrl.text.trim().isEmpty) {
                setModalState(
                  () => dialogError =
                      'Please enter or verify the certificate expiry date (YYYY-MM-DD).',
                );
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
                fromDate: extractedFromDate,
                documentNumber: docNumCtrl.text.trim(),
                fileBytes: pickedBytes,
                fileName: pickedFileName,
              );

              if (!ctx.mounted) return;
              setModalState(() => uploading = false);

              if (uploadRes['status'] == 'success') {
                Navigator.of(ctx).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '$selectedType uploaded (${uploadRes['adminStatus'] ?? 'pending'} RTO review).',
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Upload Commercial Certificate',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed:
                              uploading ? null : () => Navigator.of(ctx).pop(),
                          icon: const Icon(LucideIcons.x, size: 18),
                        ),
                      ],
                    ),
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
                      decoration: const InputDecoration(
                        labelText: 'Document Classification *',
                      ),
                      items: DocumentsScreen.supportedCategories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(c, overflow: TextOverflow.ellipsis),
                            ),
                          )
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
                      decoration: const InputDecoration(
                        labelText: 'Certificate Number (optional)',
                        hintText: 'e.g. MH01-2026-009812',
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Upload Document Scan (PDF, PNG, JPG) *',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: uploading ? null : pickPdfOrDocument,
                            icon: const Icon(LucideIcons.fileText, size: 15),
                            label: const Text('PDF / File'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: uploading
                                ? null
                                : () => pickImage(ImageSource.gallery),
                            icon: const Icon(LucideIcons.image, size: 15),
                            label: const Text('Gallery'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: uploading
                                ? null
                                : () => pickImage(ImageSource.camera),
                            icon: const Icon(LucideIcons.camera, size: 15),
                            label: const Text('Camera'),
                          ),
                        ),
                      ],
                    ),
                    if (pickedFileName != null && pickedBytes != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              pickedIsPdf
                                  ? LucideIcons.fileText
                                  : LucideIcons.fileCheck,
                              size: 16,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    pickedFileName!,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${(pickedBytes!.length / 1024).toStringAsFixed(1)} KB • ${pickedMimeType.isEmpty ? (pickedIsPdf ? 'PDF' : 'Image') : pickedMimeType}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (extractingDates)
                              const SizedBox(
                                width: 15,
                                height: 15,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (extractionNote != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: extractionSuccess
                              ? AppTheme.statusGreenBg
                              : AppTheme.statusYellowBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: extractionSuccess
                                ? const Color(0x4D0F9D91)
                                : const Color(0x4DD97706),
                          ),
                        ),
                        child: Text(
                          extractionNote!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: extractionSuccess
                                ? AppTheme.statusGreen
                                : AppTheme.statusYellow,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: expiryCtrl,
                      readOnly: true,
                      onTap: uploading ? null : pickExpiryDate,
                      decoration: InputDecoration(
                        labelText: 'Expiry Date (YYYY-MM-DD) *',
                        suffixIcon: IconButton(
                          icon: const Icon(LucideIcons.calendar, size: 18),
                          onPressed: uploading ? null : pickExpiryDate,
                        ),
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 10),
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
                          : const Icon(LucideIcons.upload, size: 17),
                      label: Text(
                        uploading
                            ? 'Uploading to Server...'
                            : 'Submit for RTO Approval',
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

    RenderedPdfPreview? pdfPreview;
    final isPdf = contentType.contains('pdf') ||
        (doc['file_path']?.toString().toLowerCase().endsWith('.pdf') ?? false);
    if (isPdf && bytes != null && bytes.isNotEmpty) {
      pdfPreview = await DocumentIoService.renderPdfFirstPage(bytes);
    }

    if (!mounted) return;
    Navigator.of(context).pop();

    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Could not open document file.',
          ),
          backgroundColor: AppTheme.statusRed,
        ),
      );
      return;
    }

    final fileBytes = bytes;
    final docTitle = (doc['name'] ?? doc['type'] ?? 'Certificate').toString();
    final safeBase =
        '${widget.vehicleNo}_${docTitle.replaceAll(RegExp(r'\s+'), '_')}';
    final downloadName = '$safeBase${isPdf ? '.pdf' : '.jpg'}';
    final mimeType = isPdf
        ? 'application/pdf'
        : (contentType.isNotEmpty ? contentType : 'image/jpeg');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(docTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Vehicle: ${widget.vehicleNo} • Valid Until: ${doc['expiry'] ?? '---'}${fromEncryptedCache ? ' • Offline Encrypted Cache' : ''}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              if (isPdf) ...[
                if (pdfPreview != null) ...[
                  Text(
                    'PDF Page 1 of ${pdfPreview.pageCount} (${(fileBytes.length / 1024).toStringAsFixed(1)} KB)',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: Image.memory(
                      pdfPreview.pngBytes,
                      fit: BoxFit.contain,
                    ),
                  ),
                ] else
                  Text(
                    'PDF document (${(fileBytes.length / 1024).toStringAsFixed(1)} KB). Tap Download to open or save a copy.\nFile: ${doc['file_path']}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
              ] else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Image.memory(fileBytes, fit: BoxFit.contain),
                ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(ctx);
              try {
                final savedPath = await DocumentIoService.saveToDownloads(
                  fileName: downloadName,
                  mimeType: mimeType,
                  bytes: fileBytes,
                );
                if (!ctx.mounted) return;
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      savedPath != null
                          ? 'Saved to $savedPath'
                          : 'Download is only supported on Android devices.',
                    ),
                    backgroundColor: savedPath != null
                        ? AppTheme.statusGreen
                        : AppTheme.statusYellow,
                  ),
                );
              } catch (e) {
                if (!ctx.mounted) return;
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Download failed: $e'),
                    backgroundColor: AppTheme.statusRed,
                  ),
                );
              }
            },
            icon: const Icon(LucideIcons.download, size: 15),
            label: const Text('Download'),
          ),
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
    // Combine the 5 mandatory website categories with any extra server categories.
    final List<String> categoriesToRender = [
      ...DocumentsScreen.supportedCategories,
      for (final d in docs)
        if (!DocumentsScreen.supportedCategories.any(
              (c) =>
                  c.toLowerCase() ==
                  (d['name'] ?? d['type'] ?? '').toString().toLowerCase(),
            ) &&
            (d['name'] ?? d['type'] ?? '').toString().trim().isNotEmpty &&
            !DocumentsScreen.supportedCategories.any(
              (c) => (d['name'] ?? d['type'] ?? '')
                  .toString()
                  .toLowerCase()
                  .contains(c.toLowerCase().split(' ').first),
            ))
          (d['name'] ?? d['type']).toString(),
    ];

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
              // Header matching website/src/pages/Documents.jsx
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Digital Document Locker',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                            letterSpacing: -0.35,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Statutory repository for Active Vehicle: ${widget.vehicleNo}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _openUploadDialog(),
                    icon: const Icon(LucideIcons.upload, size: 15),
                    label: const Text('Upload'),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Regulatory Verification Banner matching Documents.jsx lines 324-352
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppTheme.indigo50,
                      child: Icon(
                        LucideIcons.shieldCheck,
                        size: 17,
                        color: AppTheme.primary,
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Admin-Controlled Regulatory Verification: Drivers cannot manually alter validity flags. Uploaded documents enter Pending Review until approved by an authorized RTO officer.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (usingOfflineMetadata) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.statusYellowBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x4DD97706)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.wifiOff,
                        size: 16,
                        color: AppTheme.statusYellow,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Offline Vault Active: Displaying Keystore-encrypted cached certificate metadata. Connect to upload or sync.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _fetchDocs,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                )
              else if (errorResponse != null)
                BpErrorCard(
                  response: errorResponse,
                  fallbackMessage: 'Failed to load documents.',
                  onRetry: _fetchDocs,
                  onSignOut: widget.onSessionExpired,
                )
              else
                ...categoriesToRender.map((categoryName) {
                  final matched = _findMatchingDoc(categoryName);
                  return _buildDocCard(categoryName, matched);
                }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDocCard(String categoryName, Map<String, dynamic>? doc) {
    final bool hasServerRow = doc != null;
    final status = doc?['status']?.toString().toLowerCase() ?? 'invalid';
    final adminStatus =
        doc?['admin_status']?.toString().toLowerCase() ?? 'not_uploaded';
    final rejectionReason = doc?['rejection_reason']?.toString();
    final expiry = doc?['expiry']?.toString() ?? 'Not Uploaded';
    final fromDate = doc?['from_date']?.toString();
    final docNum = doc?['document_number']?.toString();
    final hasFile = doc?['file_path'] != null &&
        doc!['file_path'].toString().trim().isNotEmpty;

    final Color leftStripe = !hasServerRow
        ? AppTheme.statusYellow
        : adminStatus == 'pending'
            ? AppTheme.statusPending
            : adminStatus == 'rejected'
                ? AppTheme.statusRed
                : status == 'valid'
                    ? AppTheme.statusGreen
                    : status == 'expiring'
                        ? AppTheme.statusYellow
                        : AppTheme.statusRed;

    final BpStatusBadge badge = !hasServerRow
        ? BpStatusBadge.pending('Not Uploaded')
        : adminStatus == 'pending'
            ? BpStatusBadge.pending('Pending Review')
            : adminStatus == 'rejected'
                ? BpStatusBadge.expired('RTO Rejected')
                : status == 'valid'
                    ? BpStatusBadge.valid('Approved & Valid')
                    : status == 'expiring'
                        ? BpStatusBadge.expiring('Expiring Soon')
                        : BpStatusBadge.expired('Expired');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: leftStripe, width: 4)),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppTheme.indigo50,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    LucideIcons.fileText,
                    size: 18,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        categoryName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (docNum != null && docNum.isNotEmpty)
                            ? 'No: $docNum'
                            : 'Statutory Motor Vehicles Act',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                badge,
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                        'Valid Until / Expiry:',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Text(
                        expiry,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (fromDate != null && fromDate.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Issued On:',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        Text(
                          fromDate,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (adminStatus == 'rejected' &&
                rejectionReason != null &&
                rejectionReason.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.statusRedBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x4DDC2626)),
                ),
                child: Text(
                  'Rejection reason: $rejectionReason',
                  style: const TextStyle(
                    color: AppTheme.statusRed,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _openUploadDialog(initialDocType: categoryName),
                    icon: const Icon(LucideIcons.upload, size: 15),
                    label: Text(hasServerRow ? 'Re-upload' : 'Upload'),
                  ),
                ),
                if (hasFile) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _viewDocumentFile(doc),
                      icon: const Icon(LucideIcons.eye, size: 15),
                      label: const Text('View File'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
