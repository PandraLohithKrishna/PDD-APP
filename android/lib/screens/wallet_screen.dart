import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bp_ui.dart';

class WalletScreen extends StatefulWidget {
  final String vehicleNo;
  final VoidCallback? onSessionExpired;

  const WalletScreen({
    super.key,
    required this.vehicleNo,
    this.onSessionExpired,
  });

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  bool loading = true;
  bool paymentProviderConfigured = false;
  Map<String, dynamic>? errorResponse;
  double balance = 0;
  List<Map<String, dynamic>> transactions = [];

  @override
  void initState() {
    super.initState();
    _fetchWallet();
  }

  Future<void> _fetchWallet() async {
    setState(() {
      loading = true;
      errorResponse = null;
    });

    final res = await ApiService.getWalletBalance(widget.vehicleNo);
    if (!mounted) return;

    if (res['status'] == 'success') {
      final rawBalance = res['balance'];
      final rawTxns = res['transactions'];
      setState(() {
        balance = (rawBalance is num)
            ? rawBalance.toDouble()
            : double.tryParse(rawBalance?.toString() ?? '0') ?? 0;
        paymentProviderConfigured = res['paymentProviderConfigured'] == true;
        transactions = rawTxns is List
            ? rawTxns
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : [];
        loading = false;
      });
    } else {
      setState(() {
        errorResponse = res;
        loading = false;
      });
    }
  }

  Future<void> _showTopupDialog() async {
    final amountCtrl = TextEditingController(text: '2000');
    final idemKey = 'demo_credit_${DateTime.now().microsecondsSinceEpoch}';
    bool submitting = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setModalState) => AlertDialog(
          title: const Text('Add Demo Credit (Test Ledger)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'No payment gateway is configured. Credits apply only to a simulated demo ledger (no real money).',
                style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Demo Credit Amount (₹)',
                  prefixIcon: Icon(LucideIcons.indianRupee, size: 17),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [1000, 2500, 5000]
                    .map(
                      (preset) => ActionChip(
                        label: Text('+ ₹$preset'),
                        onPressed: submitting
                            ? null
                            : () => setModalState(
                                  () => amountCtrl.text = preset.toString(),
                                ),
                      ),
                    )
                    .toList(),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(
                  dialogError!,
                  style: const TextStyle(
                    color: AppTheme.statusRed,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(c).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final amount = double.tryParse(amountCtrl.text.trim());
                      if (amount == null || amount <= 0) {
                        setModalState(() =>
                            dialogError = 'Enter a valid positive amount.');
                        return;
                      }
                      setModalState(() {
                        submitting = true;
                        dialogError = null;
                      });
                      final res = await ApiService.demoCredit(
                        vehicleNo: widget.vehicleNo,
                        amount: amount,
                        idempotencyKey: idemKey,
                      );
                      if (!c.mounted) return;
                      setModalState(() => submitting = false);
                      if (res['status'] == 'success') {
                        Navigator.of(c).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res['message']?.toString() ??
                                  'Demo ledger credit recorded.',
                            ),
                            backgroundColor: AppTheme.statusGreen,
                          ),
                        );
                        await _fetchWallet();
                      } else {
                        setModalState(() => dialogError =
                            res['message']?.toString() ??
                                'Demo credit failed.');
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Confirm Demo Credit'),
            ),
          ],
        ),
      ),
    );
    amountCtrl.dispose();
  }

  Future<void> _showDeductTollDialog() async {
    final locationCtrl = TextEditingController(text: 'Vapi Checkpost');
    final amountCtrl = TextEditingController(text: '500');
    final idemKey = 'toll_deduct_${DateTime.now().microsecondsSinceEpoch}';
    bool submitting = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (c, setModalState) => AlertDialog(
          title: const Text('Simulate Checkpost Deduction'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: locationCtrl,
                decoration: const InputDecoration(
                  labelText: 'Checkpost / Toll Plaza',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Fee Amount (₹)',
                  prefixIcon: Icon(LucideIcons.indianRupee, size: 17),
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(
                  dialogError!,
                  style: const TextStyle(
                    color: AppTheme.statusRed,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(c).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final amount = double.tryParse(amountCtrl.text.trim());
                      final location = locationCtrl.text.trim();
                      if (location.isEmpty) {
                        setModalState(
                            () => dialogError = 'Enter checkpost location.');
                        return;
                      }
                      if (amount == null || amount <= 0) {
                        setModalState(
                            () => dialogError = 'Enter a valid positive fee.');
                        return;
                      }
                      setModalState(() {
                        submitting = true;
                        dialogError = null;
                      });
                      final res = await ApiService.deductToll(
                        vehicleNo: widget.vehicleNo,
                        amount: amount,
                        location: location,
                        idempotencyKey: idemKey,
                      );
                      if (!c.mounted) return;
                      setModalState(() => submitting = false);
                      if (res['status'] == 'success') {
                        Navigator.of(c).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res['message']?.toString() ??
                                  'Ledger deduction recorded.',
                            ),
                            backgroundColor: AppTheme.statusGreen,
                          ),
                        );
                        await _fetchWallet();
                      } else {
                        setModalState(() => dialogError =
                            res['message']?.toString() ?? 'Deduction failed.');
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Deduct'),
            ),
          ],
        ),
      ),
    );
    locationCtrl.dispose();
    amountCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }

    if (errorResponse != null) {
      return BpErrorCard(
        response: errorResponse,
        fallbackMessage: 'Failed to load wallet ledger.',
        onRetry: _fetchWallet,
        onSignOut: widget.onSessionExpired,
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchWallet,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Demo / Test Ledger',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
                letterSpacing: -0.35,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Simulated checkpost balance for ${widget.vehicleNo} (no real funds)',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            if (!paymentProviderConfigured) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.indigo50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.primary.withOpacity(0.25)),
                ),
                child: const Text(
                  'Demo/Test Ledger Only: No live payment gateway is configured. Balances do not reflect real money.',
                  style: TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                ),
              ),
            ],
            const SizedBox(height: 14),

            // Balance Hero Card aligned with BorderPass Primary Dark/Cobalt palette
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTheme.primaryDark, AppTheme.darkSurface],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x26E5E9F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DEMO LEDGER BALANCE (TEST)',
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '₹${balance.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _showTopupDialog,
                          icon: const Icon(LucideIcons.plusCircle, size: 16),
                          label: const Text('Demo Credit'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _showDeductTollDialog,
                          icon: const Icon(LucideIcons.arrowUpRight, size: 16),
                          label: const Text('Simulate Toll'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white38),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            const Text(
              'Transaction Ledger',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            if (transactions.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: const Center(
                  child: Text(
                    'No wallet transactions recorded yet.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: transactions.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: AppTheme.borderColor),
                  itemBuilder: (_, idx) {
                    final txn = transactions[idx];
                    final type = txn['type']?.toString().toLowerCase() ?? '';
                    final isCredit = type == 'credit' || type == 'topup';
                    final amount = txn['amount'] ?? 0;
                    return ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: isCredit
                              ? AppTheme.statusGreenBg
                              : AppTheme.statusRedBg,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          isCredit
                              ? LucideIcons.arrowDownLeft
                              : LucideIcons.arrowUpRight,
                          color: isCredit
                              ? AppTheme.statusGreen
                              : AppTheme.statusRed,
                          size: 17,
                        ),
                      ),
                      title: Text(
                        txn['description']?.toString() ?? 'Wallet Entry',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        txn['time']?.toString() ?? '',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      trailing: Text(
                        '${isCredit ? '+' : '-'}₹$amount',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: isCredit
                              ? AppTheme.statusGreen
                              : AppTheme.statusRed,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
