import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/blood_request.dart';
import '../../providers.dart';
import '../../utils/blood_compatibility.dart';
import '../../utils/contact_launcher.dart';
import '../../widgets/group_chip.dart';

/// Feed of open requests. Each card shows whether the current donor's blood
/// group is compatible, and lets them offer to help. Contact details are
/// revealed only AFTER the donor taps "I can help" (privacy guardrail) — the
/// phone number is never stored in the world-readable request document.
class RequestFeedScreen extends ConsumerWidget {
  const RequestFeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    final requestsAsync = ref.watch(_openRequestsProvider);

    return requestsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (requests) {
        if (requests.isEmpty) {
          return const Center(child: Text('No open requests right now.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: requests.length,
          itemBuilder: (context, i) {
            final r = requests[i];
            final canHelp = me != null &&
                BloodCompatibility.canDonate(
                  donorGroup: me.bloodGroup,
                  recipientGroup: r.bloodGroup,
                );
            return _RequestCard(request: r, canHelp: canHelp);
          },
        );
      },
    );
  }
}

/// Local provider so this file is self-contained.
final _openRequestsProvider = StreamProvider<List<BloodRequest>>((ref) =>
    ref.watch(firestoreServiceProvider).watchOpenRequests());

class _RequestCard extends ConsumerWidget {
  final BloodRequest request;
  final bool canHelp;

  const _RequestCard({required this.request, required this.canHelp});

  /// Look up the requester's contact only when the donor offers to help,
  /// then present Call / WhatsApp actions. The acceptance is recorded first so
  /// the requester's live board updates and the server notifies them.
  Future<void> _offerHelp(BuildContext context, WidgetRef ref) async {
    final me = ref.read(currentUserProvider).value;
    if (me != null) {
      try {
        await ref.read(firestoreServiceProvider).acceptRequest(request, me);
      } catch (_) {
        // Non-fatal: still let the donor reach the requester directly.
      }
    }
    final requester =
        await ref.read(firestoreServiceProvider).getUser(request.requesterId);
    if (requester == null || requester.phone.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Requester contact unavailable.')));
      }
      return;
    }
    if (!context.mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('Contact ${request.requesterName}'),
              subtitle: Text(requester.phone),
            ),
            ListTile(
              leading: const Icon(Icons.call, color: Colors.green),
              title: const Text('Call'),
              onTap: () => ContactLauncher.call(requester.phone),
            ),
            ListTile(
              leading: const Icon(Icons.chat, color: Colors.green),
              title: const Text('WhatsApp'),
              onTap: () => ContactLauncher.whatsapp(
                requester.phone,
                message:
                    'Hi, I can donate ${request.bloodGroup} blood. How can I help?',
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                      Text('${request.unitsNeeded} unit(s) needed',
                          style:
                              const TextStyle(fontWeight: FontWeight.bold)),
                      Text('${request.hospitalName}, ${request.area}'),
                    ],
                  ),
                ),
                UrgencyBadge(urgency: request.urgency),
              ],
            ),
            if (request.address.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.place_outlined, size: 16),
                  const SizedBox(width: 4),
                  Expanded(child: Text(request.address)),
                ],
              ),
            ],
            if (request.patientCondition.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Condition: ${request.patientCondition}'),
            ],
            const SizedBox(height: 12),
            if (canHelp)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.volunteer_activism),
                  label: const Text('I can help'),
                  onPressed: () => _offerHelp(context, ref),
                ),
              )
            else
              const Text(
                  'Your blood group is not compatible with this request.',
                  style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
