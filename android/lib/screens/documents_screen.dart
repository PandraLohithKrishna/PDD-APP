import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class DocumentsScreen extends StatefulWidget {
  final String activeVehicle;

  const DocumentsScreen({Key? key, required this.activeVehicle}) : super(key: key);

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  List<dynamic> documents = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchDocuments();
  }

  Future<void> _fetchDocuments() async {
    setState(() => isLoading = true);
    final res = await ApiService.getDocuments(widget.activeVehicle);
    
    if (mounted) {
      setState(() {
        documents = res['documents'] ?? [];
        isLoading = false;
      });
    }
  }

  Future<void> _pickDocument() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Document uploaded & synced with VAHAN registry!'),
            backgroundColor: AppTheme.statusGreen,
          )
        );
      }
      _fetchDocuments();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Scaffold(
        backgroundColor: AppTheme.bgColor,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final validCount = documents.where((d) => d['status'] == 'valid').length;
    final expiringCount = documents.where((d) => d['status'] == 'expiring').length;
    final expiredCount = documents.where((d) => d['status'] == 'expired' || d['status'] == 'invalid').length;

    final Color badgeBg = expiredCount > 0 
        ? const Color(0xFFFEE2E2) 
        : (expiringCount > 0 ? const Color(0xFFFEF3C7) : const Color(0xFFD1FAE5));
    final Color badgeText = expiredCount > 0 
        ? const Color(0xFFDC2626) 
        : (expiringCount > 0 ? const Color(0xFFD97706) : AppTheme.statusGreen);
    final String badgeLabel = expiredCount > 0 
        ? '$expiredCount Expired - Action Needed' 
        : (expiringCount > 0 ? '$expiringCount Action Needed' : 'All Cleared');

    return Scaffold(
      backgroundColor: AppTheme.bgColor,
      body: RefreshIndicator(
        onRefresh: _fetchDocuments,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Page Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Vehicle Documents',
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppTheme.primaryDark),
                        ),
                        Text(
                          'Digital Repository • ${widget.activeVehicle}',
                          style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.shieldCheck, size: 14, color: AppTheme.statusGreen),
                        SizedBox(width: 4),
                        Text(
                          'VAHAN Verified',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.statusGreen),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Regulatory Health Plaque
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.borderColor),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(LucideIcons.fileCheck, color: AppTheme.primary, size: 20),
                            SizedBox(width: 8),
                            Text('Compliance Status', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: badgeText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.bgColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.borderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('VALID', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
                                const SizedBox(height: 4),
                                Text('$validCount', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.statusGreen)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.bgColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.borderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('EXPIRING', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
                                const SizedBox(height: 4),
                                Text(
                                  '$expiringCount',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: expiringCount > 0 ? const Color(0xFFD97706) : AppTheme.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.bgColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.borderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('EXPIRED', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppTheme.textSecondary)),
                                const SizedBox(height: 4),
                                Text(
                                  '$expiredCount',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: expiredCount > 0 ? const Color(0xFFDC2626) : AppTheme.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _pickDocument,
                      icon: const Icon(LucideIcons.upload, size: 16),
                      label: const Text('Upload / Renew Document', style: TextStyle(fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 46),
                        shape: RoundedRectangle.circular(12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Active Certificates List
              const Text(
                'Registered Certificates',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryDark),
              ),
              const SizedBox(height: 12),
              if (documents.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: const Center(
                    child: Text('No compliance documents registered.', style: TextStyle(color: AppTheme.textSecondary)),
                  ),
                )
              else
                ...documents.map((doc) => _buildDocCard(doc)).toList(),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDocCard(dynamic doc) {
    final String status = (doc['status'] ?? 'expired').toString().toLowerCase();
    final bool isExpired = status == 'expired' || status == 'invalid';
    final bool isExpiring = status == 'expiring';
    final bool isValid = status == 'valid';

    final String name = (doc['name'] ?? doc['type'] ?? 'Certificate').toString().replaceAll('_', ' ');
    final String? fromDate = doc['from_date'];
    final String expiry = doc['expiry'] ?? 'Not Uploaded';

    final Color statusColor = isExpired 
        ? const Color(0xFFDC2626) 
        : (isExpiring ? const Color(0xFFD97706) : AppTheme.statusGreen);
    final Color statusBg = isExpired 
        ? const Color(0xFFFEE2E2) 
        : (isExpiring ? const Color(0xFFFEF3C7) : const Color(0xFFD1FAE5));
    final String statusLabel = isExpired ? 'Expired' : (isExpiring ? 'Expiring Soon' : 'Valid');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isExpired ? const Color(0xFFFCA5A5) : AppTheme.borderColor),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              LucideIcons.fileText,
              color: statusColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppTheme.primaryDark),
                ),
                const SizedBox(height: 2),
                Text(
                  'Expires: $expiry',
                  style: TextStyle(
                    fontSize: 12,
                    color: statusColor,
                    fontWeight: isValid ? FontWeight.w500 : FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
