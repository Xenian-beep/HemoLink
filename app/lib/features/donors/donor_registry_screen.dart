import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_user.dart';
import '../../providers.dart';
import '../../utils/bd_locations.dart';
import '../../utils/blood_compatibility.dart';
import '../../widgets/group_chip.dart';
import '../profile/profile_setup_screen.dart';
import '../request/create_request_screen.dart';

/// Donor registry (stored at users/{uid} in Firestore): every registered
/// donor with their blood group and location, filterable by group, district
/// and availability. Phone numbers are deliberately NOT shown here — active
/// donors are alerted by push when a request is posted, and a donor shares
/// their contact by accepting (see firestore.rules).
class DonorRegistryScreen extends ConsumerStatefulWidget {
  const DonorRegistryScreen({super.key});

  @override
  ConsumerState<DonorRegistryScreen> createState() =>
      _DonorRegistryScreenState();
}

class _DonorRegistryScreenState extends ConsumerState<DonorRegistryScreen> {
  String _group = 'All';
  String _division = 'All';
  String _district = 'All';
  bool _activeOnly = false;

  bool _isActive(AppUser d) => d.isAvailable && d.isEligibleToDonate;

  @override
  Widget build(BuildContext context) {
    final stream = ref.read(firestoreServiceProvider).watchDonors(
          bloodGroup: _group == 'All' ? null : _group,
          district: _district == 'All' ? null : _district,
        );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _group,
                      decoration: const InputDecoration(
                          labelText: 'Blood group',
                          border: OutlineInputBorder(),
                          isDense: true),
                      items: ['All', ...BloodCompatibility.allGroups]
                          .map((g) =>
                              DropdownMenuItem(value: g, child: Text(g)))
                          .toList(),
                      onChanged: (v) => setState(() => _group = v!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _division,
                      decoration: const InputDecoration(
                          labelText: 'Division',
                          border: OutlineInputBorder(),
                          isDense: true),
                      items: ['All', ...BdLocations.divisionNames]
                          .map((d) =>
                              DropdownMenuItem(value: d, child: Text(d)))
                          .toList(),
                      onChanged: (v) => setState(() {
                        _division = v!;
                        _district = 'All';
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(_division),
                      initialValue: _district,
                      decoration: const InputDecoration(
                          labelText: 'District',
                          border: OutlineInputBorder(),
                          isDense: true),
                      items: [
                        'All',
                        ...(_division == 'All'
                            ? BdLocations.allDistricts
                            : BdLocations.districtsOf(_division)),
                      ]
                          .map((d) =>
                              DropdownMenuItem(value: d, child: Text(d)))
                          .toList(),
                      onChanged: (v) => setState(() => _district = v!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilterChip(
                    label: const Text('Active now'),
                    avatar: Icon(Icons.bolt,
                        size: 18,
                        color: _activeOnly ? Colors.white : Colors.green),
                    selected: _activeOnly,
                    onSelected: (v) => setState(() => _activeOnly = v),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<AppUser>>(
            stream: stream,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(child: Text('Error: ${snap.error}'));
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              // Client-side polish: division filter, active filter, sort
              // active donors first, then by name.
              var donors = snap.data!
                  .where((d) => d.name.isNotEmpty && d.bloodGroup.isNotEmpty)
                  .where((d) =>
                      _division == 'All' ||
                      BdLocations.divisionOfDistrict(d.area) == _division)
                  .toList();
              final activeCount = donors.where(_isActive).length;
              if (_activeOnly) donors = donors.where(_isActive).toList();
              donors.sort((a, b) {
                final act = (_isActive(b) ? 1 : 0) - (_isActive(a) ? 1 : 0);
                return act != 0 ? act : a.name.compareTo(b.name);
              });

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Text(
                      '${donors.length} donor${donors.length == 1 ? '' : 's'}'
                      ' • $activeCount active now',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Expanded(
                    child: donors.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'No donors match these filters yet.\n'
                                'Every sign-up joins the registry automatically.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 96),
                            itemCount: donors.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) =>
                                _DonorTile(donor: donors[i]),
                          ),
                  ),
                  // How contact works: a request alerts active donors by push;
                  // numbers stay private until a donor accepts.
                  Material(
                    elevation: 8,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Need blood? Post a request — every active, '
                            'compatible donor nearby is alerted instantly. '
                            'Numbers stay private until a donor accepts.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.how_to_reg),
                                  label: const Text('My donor profile'),
                                  onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const ProfileSetupScreen())),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.icon(
                                  icon:
                                      const Icon(Icons.notifications_active),
                                  label: const Text('Post a request'),
                                  onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const CreateRequestScreen())),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DonorTile extends StatelessWidget {
  final AppUser donor;
  const _DonorTile({required this.donor});

  @override
  Widget build(BuildContext context) {
    final active = donor.isAvailable && donor.isEligibleToDonate;
    // A donor is only actually reachable once a device has registered a push
    // token. Someone who joined through the website and never opened the app
    // has none, and matchDonorsOnRequest skips them — so "gets alerts" would
    // be a promise the system cannot keep.
    final reachable = (donor.fcmToken ?? '').isNotEmpty;
    final String status;
    final Color statusColor;
    if (active && reachable) {
      status = 'Active — gets alerts';
      statusColor = Colors.green;
    } else if (active) {
      status = 'Active — app not installed, cannot be alerted';
      statusColor = Colors.orange;
    } else if (!donor.isEligibleToDonate) {
      status = 'Recovering — eligible in ${donor.daysUntilEligible} days';
      statusColor = Colors.orange;
    } else {
      status = 'Unavailable';
      statusColor = Colors.grey;
    }

    return ListTile(
      leading: GroupChip(bloodGroup: donor.bloodGroup, size: 42),
      title: Row(
        children: [
          Flexible(
            child: Text(donor.name,
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (donor.verifiedBadge)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.verified, size: 16, color: Colors.blue),
            ),
        ],
      ),
      subtitle: Text('${donor.area.isEmpty ? 'Location not set' : donor.area}'
          ' • $status'),
      trailing: Icon(Icons.circle, size: 12, color: statusColor),
    );
  }
}
