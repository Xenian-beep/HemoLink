import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/hospital.dart';
import '../../providers.dart';
import '../../utils/contact_launcher.dart';

/// Hospital directory with a district filter. Locations open in the phone's
/// maps app (no Google Maps API key required); phone numbers open the dialer.
class HospitalListScreen extends ConsumerStatefulWidget {
  const HospitalListScreen({super.key});

  @override
  ConsumerState<HospitalListScreen> createState() =>
      _HospitalListScreenState();
}

class _HospitalListScreenState extends ConsumerState<HospitalListScreen> {
  String _division = 'All';
  String _district = 'All';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final hospitalsAsync = ref.watch(hospitalsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Hospitals')),
      body: hospitalsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (all) {
          final divisions = <String>{'All', ...all.map((h) => h.division)}
              .toList()
            ..sort();
          final inDivision = _division == 'All'
              ? all
              : all.where((h) => h.division == _division).toList();
          final districts = <String>{
            'All',
            ...inDivision.map((h) => h.district),
          }.toList()
            ..sort();
          if (!districts.contains(_district)) _district = 'All';

          final q = _query.trim().toLowerCase();
          final filtered = inDivision.where((h) {
            if (_district != 'All' && h.district != _district) return false;
            if (q.isEmpty) return true;
            return h.name.toLowerCase().contains(q) ||
                h.area.toLowerCase().contains(q) ||
                h.district.toLowerCase().contains(q);
          }).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search hospital, area or district',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _division,
                        decoration: const InputDecoration(
                          labelText: 'Division',
                          border: OutlineInputBorder(),
                        ),
                        items: divisions
                            .map((d) =>
                                DropdownMenuItem(value: d, child: Text(d)))
                            .toList(),
                        onChanged: (v) => setState(() {
                          _division = v!;
                          _district = 'All';
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(_division),
                        initialValue: _district,
                        decoration: const InputDecoration(
                          labelText: 'District',
                          border: OutlineInputBorder(),
                        ),
                        items: districts
                            .map((d) =>
                                DropdownMenuItem(value: d, child: Text(d)))
                            .toList(),
                        onChanged: (v) => setState(() => _district = v!),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('No hospitals match.'))
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) =>
                            _HospitalTile(hospital: filtered[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HospitalTile extends StatelessWidget {
  final Hospital hospital;
  const _HospitalTile({required this.hospital});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        hospital.hasBloodBank ? Icons.bloodtype : Icons.local_hospital,
        color: hospital.hasBloodBank ? Colors.red : Colors.blueGrey,
      ),
      title: Text(hospital.name),
      subtitle: Text(
          '${hospital.area.isNotEmpty ? "${hospital.area} • " : ""}${hospital.district} • ${hospital.type}${hospital.hasBloodBank ? " • Blood bank" : ""}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hospital.contact.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.call),
              tooltip: 'Call',
              onPressed: () => ContactLauncher.call(hospital.contact),
            ),
          IconButton(
            icon: const Icon(Icons.map),
            tooltip: 'Open in maps',
            onPressed: () =>
                launchUrl(hospital.mapsUri, mode: LaunchMode.externalApplication),
          ),
        ],
      ),
    );
  }
}
