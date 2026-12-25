import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/blood_request.dart';
import '../../providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/contact_launcher.dart';
import '../../widgets/group_chip.dart';

/// The requester's own requests: a LIVE BOARD of donors who accepted
/// (with one-tap call/WhatsApp), mark-fulfilled, and a free emergency
/// re-alert. Blasts are free for everyone — money is never attached to a
/// request — but the server rate-limits them to prevent alert fatigue.
class MyRequestsScreen extends ConsumerWidget {
  const MyRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authStateProvider).value?.uid;
    if (uid == null) return const SizedBox.shrink();
    final mine = ref.watch(_myRequestsProvider(uid));

    return Scaffold(
      appBar: AppBar(title: const Text('My requests')),
      body: mine.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (requests) {
          if (requests.isEmpty) {
            return const Center(child: Text('You have no requests yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: requests.length,
            itemBuilder: (_, i) => _MyRequestCard(request: requests[i]),
          );
        },
      ),
    );
  }
}

final _myRequestsProvider =
    StreamProvider.family<List<BloodRequest>, String>((ref, uid) =>
        ref.watch(firestoreServiceProvider).watchMyRequests(uid));

/// Live stream of donors who tapped "I can help" on a request.
final _responsesProvider =
    StreamProvider.family<List<Map<String, dynamic>>, String>((ref, id) =>
        ref.watch(firestoreServiceProvider).watchResponses(id));

class _MyRequestCard extends ConsumerWidget {
  final BloodRequest request;
  const _MyRequestCard({required this.request});

  Future<void> _emergencyBlast(BuildContext context, WidgetRef ref) async {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sending emergency re-alert...')));
    try {
      final sent = await ref
          .read(functionsServiceProvider)
          .sendEmergencyBlast(request.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Emergency alert sent to $sent donors.')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOpen = request.status == RequestStatus.open;
    final responses = ref.watch(_responsesProvider(request.id)).value ?? [];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GroupChip(bloodGroup: request.bloodGroup),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${request.hospitalName}, ${request.area}',
                          style:
                              const TextStyle(fontWeight: FontWeight.bold)),
                      if (request.address.isNotEmpty) Text(request.address),
                      Text('Status: ${request.status.name}'),
                    ],
                  ),
                ),
                UrgencyBadge(urgency: request.urgency),
              ],
            ),
            // ---- Live board: donors who accepted ----
            if (responses.isNotEmpty) ...[
              const Divider(),
              Text('${responses.length} donor(s) accepted',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: DbColors.teal)),
              for (final r in responses)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: GroupChip(
                      bloodGroup: (r['bloodGroup'] ?? '?') as String,
                      size: 36),
                  title: Text((r['donorName'] ?? 'Donor') as String),
                  subtitle: Text((r['donorPhone'] ?? '') as String),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.call, color: DbColors.teal),
                        tooltip: 'Call donor',
                        onPressed: () => ContactLauncher.call(
                            (r['donorPhone'] ?? '') as String),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chat, color: DbColors.teal),
                        tooltip: 'WhatsApp donor',
                        onPressed: () => ContactLauncher.whatsapp(
                          (r['donorPhone'] ?? '') as String,
                          message:
                              'Hi ${r['donorName']}, thank you for accepting my '
                              'blood request at ${request.hospitalName}.',
                        ),
                      ),
                    ],
                  ),
                ),
            ] else if (isOpen) ...[
              const SizedBox(height: 6),
              const Text('No donor has accepted yet — hang in there.',
                  style: TextStyle(color: DbColors.slate)),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (isOpen)
                  TextButton(
                    onPressed: () => ref
                        .read(firestoreServiceProvider)
                        .updateRequestStatus(
                            request.id, RequestStatus.fulfilled),
                    child: const Text('Mark fulfilled'),
                  ),
                if (isOpen)
                  FilledButton.icon(
                    icon: const Icon(Icons.emergency_share),
                    label: const Text('Re-alert donors'),
                    onPressed: () => _emergencyBlast(context, ref),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
