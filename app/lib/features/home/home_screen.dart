import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../../widgets/group_chip.dart';
import '../assistant/assistant_screen.dart';
import '../blood_banks/register_blood_bank_screen.dart';
import '../donors/donor_registry_screen.dart';
import '../hospitals/hospital_list_screen.dart';
import '../payment/support_screen.dart';
import '../profile/nid_verification_screen.dart';
import '../profile/profile_setup_screen.dart';
import '../request/create_request_screen.dart';
import '../request/my_requests_screen.dart';
import '../request/request_feed_screen.dart';

/// Main shell after login. Tab 0 = requests feed (donor view),
/// Tab 1 = donor registry, Tab 2 = my profile + availability toggle.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tab = 0;
  StreamSubscription? _fcmSub;

  @override
  void initState() {
    super.initState();
    // Register for push here as well as at profile setup. Donors who joined
    // through the website already have a profile, so AuthGate routes them
    // straight to this screen and ProfileSetupScreen never runs — without
    // this they would never store an fcmToken, and matchDonorsOnRequest
    // silently skips every donor that has none.
    final uid = ref.read(authStateProvider).value?.uid;
    if (uid != null) {
      unawaited(ref.read(fcmServiceProvider).init(uid));
    }

    // Surface pushes that arrive while the app is open (FR-4): the OS only
    // shows notifications for a backgrounded app, so foreground ones need UI.
    _fcmSub = ref.read(fcmServiceProvider).onForegroundMessage.listen((msg) {
      final n = msg.notification;
      if (n == null || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${n.title ?? 'Alert'}\n${n.body ?? ''}'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'View',
          onPressed: () => setState(() => _tab = 0),
        ),
      ));
    });
  }

  @override
  void dispose() {
    _fcmSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset('assets/hemolink_logo.png', height: 34),
            const SizedBox(width: 10),
            const Text('HemoLink',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authServiceProvider).signOut(),
          ),
        ],
      ),
      body: switch (_tab) {
        0 => const RequestFeedScreen(),
        1 => const DonorRegistryScreen(),
        _ => _ProfileTab(),
      },
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const CreateRequestScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Request blood'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.list_alt), label: 'Requests'),
          const NavigationDestination(
              icon: Icon(Icons.bloodtype_outlined),
              selectedIcon: Icon(Icons.bloodtype),
              label: 'Donors'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: me?.verifiedBadge ?? false,
              label: const Icon(Icons.verified, size: 10, color: Colors.white),
              child: const Icon(Icons.person),
            ),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _ProfileTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    if (me == null) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          leading: GroupChip(bloodGroup: me.bloodGroup),
          title: Row(
            children: [
              Text(me.name),
              if (me.verifiedBadge)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.verified, size: 16, color: Colors.blue),
                ),
            ],
          ),
          subtitle: Text('${me.phone}\n${me.area}'),
          isThreeLine: true,
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Available to donate'),
          subtitle: Text(me.isEligibleToDonate
              ? 'You may receive alerts for compatible requests'
              : 'Eligible again in ${me.daysUntilEligible} days'),
          value: me.isAvailable && me.isEligibleToDonate,
          onChanged: me.isEligibleToDonate
              ? (v) => ref
                  .read(firestoreServiceProvider)
                  .setAvailability(me.uid, v)
              : null,
        ),
        ListTile(
          leading: const Icon(Icons.favorite, color: Colors.red),
          title: const Text('I donated today'),
          subtitle: const Text('Resets your 90-day eligibility clock'),
          onTap: () => _confirmDonation(context, ref, me.uid),
        ),
        ListTile(
          leading: const Icon(Icons.how_to_reg),
          title: const Text('Edit donor profile'),
          subtitle: const Text('Name, blood group, district, availability'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const ProfileSetupScreen())),
        ),
        const Divider(),
        ListTile(
          leading: Icon(
            me.verifiedBadge ? Icons.verified : Icons.verified_outlined,
            color: me.verifiedBadge ? Colors.blue : null,
          ),
          title: Text(me.verifiedBadge
              ? 'Verified donor'
              : me.verificationSubmitted
                  ? 'Verification pending'
                  : 'Get verified'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const NidVerificationScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.local_hospital),
          title: const Text('Hospital directory'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const HospitalListScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.add_business_outlined),
          title: const Text('Register blood bank'),
          subtitle: const Text('For authorized blood bank staff'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const RegisterBloodBankScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.assignment_ind),
          title: const Text('My requests'),
          subtitle: const Text('Manage & send emergency alerts'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const MyRequestsScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.smart_toy_outlined),
          title: const Text('Blood donation assistant'),
          subtitle: const Text('Eligibility, care & how-to — Bangla/English'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const AssistantScreen())),
        ),
        const Divider(),
        // Voluntary platform support only — blood is NEVER bought or sold and
        // no payment is ever attached to a request (docs 01/08, BD law 2002).
        ListTile(
          leading: const Icon(Icons.volunteer_activism_outlined),
          title: const Text('Support the platform'),
          subtitle: const Text('Voluntary donation — keeps alerts free'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const SupportScreen())),
        ),
      ],
    );
  }

  Future<void> _confirmDonation(
      BuildContext context, WidgetRef ref, String uid) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Record donation?'),
        content: const Text(
            'This marks you as unavailable and starts the 90-day recovery period.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm')),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(firestoreServiceProvider)
          .recordDonation(uid, DateTime.now());
    }
  }
}
