import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../../theme/app_theme.dart';

/// Voluntary "support the platform" donations via bKash / Nagad (FR-9).
///
/// Hard rule (docs 01 & 08, Safe Blood Transfusion Act 2002): money is NEVER
/// attached to a blood request or a donor. Emergency alerts are free for
/// everyone; these contributions only cover SMS/hosting costs, and every taka
/// is shown on the public transparency ledger on the website.
///
/// Flow: pick an amount → pay in the bKash/Nagad app → enter the transaction
/// id → the SERVER (verifyPayment Cloud Function) confirms with the provider
/// and records it in the payments ledger. Until real merchant credentials are
/// wired in, verification returns "not verified" — expected in sandbox.
class SupportScreen extends ConsumerWidget {
  const SupportScreen({super.key});

  static const _amounts = [50, 100, 250, 500];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Support the platform')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Blood is never bought or sold on HemoLink. Alerts are free '
                'for every patient. Your voluntary contribution pays for the '
                'SMS gateway and hosting, and appears on the public '
                'transparency ledger.',
                style: TextStyle(fontSize: 16),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final taka in _amounts)
            Card(
              child: ListTile(
                leading:
                    const Icon(Icons.favorite, color: DbColors.crimson),
                title: Text('Contribute ৳$taka'),
                trailing: Wrap(
                  spacing: 6,
                  children: [
                    OutlinedButton(
                      onPressed: () => _pay(context, ref, 'bkash', taka),
                      child: const Text('bKash'),
                    ),
                    OutlinedButton(
                      onPressed: () => _pay(context, ref, 'nagad', taka),
                      child: const Text('Nagad'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pay(BuildContext context, WidgetRef ref, String provider,
      int amount) async {
    // In production: open the provider's checkout (SDK/URL) here, then read
    // back the transaction id automatically. For sandbox, collect it manually.
    final trxId = await showDialog<String>(
      context: context,
      builder: (_) {
        final ctrl = TextEditingController();
        return AlertDialog(
          title: Text('Confirm $provider payment of ৳$amount'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Complete the ৳$amount payment in your $provider app, '
                  'then enter the Transaction ID below.'),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'Transaction ID',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, ctrl.text.trim()),
                child: const Text('Verify')),
          ],
        );
      },
    );
    if (trxId == null || trxId.isEmpty) return;
    if (!context.mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Verifying payment...')));
    try {
      await ref.read(functionsServiceProvider).verifyPayment(
            provider: provider,
            trxId: trxId,
            expectedAmount: amount,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Thank you! Your contribution was recorded.')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payment not verified: ${_msg(e)}')));
    }
  }

  String _msg(Object e) {
    final s = e.toString();
    return s.length > 120 ? '${s.substring(0, 120)}…' : s;
  }
}
