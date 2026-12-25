import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_user.dart';
import '../../models/blood_request.dart';
import '../../models/hospital.dart';
import '../../providers.dart';
import '../../utils/bd_locations.dart';
import '../../utils/blood_compatibility.dart';

/// Create a blood request. Saving it triggers the matchDonorsOnRequest Cloud
/// Function, which pushes alerts to compatible, nearby, available donors.
class CreateRequestScreen extends ConsumerStatefulWidget {
  const CreateRequestScreen({super.key});

  @override
  ConsumerState<CreateRequestScreen> createState() =>
      _CreateRequestScreenState();
}

class _CreateRequestScreenState extends ConsumerState<CreateRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _area = TextEditingController();
  final _hospital = TextEditingController();
  final _hospitalFocus = FocusNode();
  final _address = TextEditingController();
  final _idNumber = TextEditingController();
  final _reasonDetails = TextEditingController();
  String _idType = BdLocations.identityDocTypes.first;
  String _bloodGroup = BloodCompatibility.allGroups.first;
  String _division = BdLocations.divisionNames.first;
  String? _district;
  String? _reason;
  int _units = 1;
  RequestUrgency _urgency = RequestUrgency.urgent;
  bool _saving = false;

  /// Coordinates of the chosen hospital, when the directory knows them.
  /// Null → the request falls back to district matching.
  GeoPoint? _location;

  @override
  void initState() {
    super.initState();
    // Prefill location from the requester's profile for convenience.
    final me = ref.read(currentUserProvider).value;
    if (me != null) {
      final div = BdLocations.divisionOfDistrict(me.area);
      if (div != null) {
        _division = div;
        _district = me.area;
      }
    }
  }

  @override
  void dispose() {
    _area.dispose();
    _hospital.dispose();
    _hospitalFocus.dispose();
    _address.dispose();
    _idNumber.dispose();
    _reasonDetails.dispose();
    super.dispose();
  }

  /// Hospitals matching the typed area (e.g. "Mirpur") and/or hospital name.
  /// Area matches locality, hospital name and district — so "Mirpur" lists
  /// every public and private hospital in Mirpur.
  Iterable<Hospital> _hospitalMatches(List<Hospital> all, String nameQuery) {
    final area = _area.text.trim().toLowerCase();
    final q = nameQuery.trim().toLowerCase();
    if (area.isEmpty && q.isEmpty) return const [];
    final matches = all.where((h) {
      if (area.isNotEmpty) {
        final hay = '${h.area} ${h.name} ${h.district}'.toLowerCase();
        if (!hay.contains(area)) return false;
      }
      if (q.isNotEmpty && !h.name.toLowerCase().contains(q)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return matches.take(15);
  }

  /// "Reason — details" (or just the reason/details alone). Kept in the
  /// existing patientCondition field so the feed, website and notification
  /// texts keep working unchanged.
  String get _patientCondition {
    final details = _reasonDetails.text.trim();
    if (_reason == 'Other') return details;
    if (details.isEmpty) return _reason ?? '';
    return '$_reason — $details';
  }

  Future<void> _submit(AppUser me) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final firestore = ref.read(firestoreServiceProvider);
    // Safety: the requester's identity document goes to their client-unreadable
    // private doc — the public request only carries the hospital address.
    final idNumber = _idNumber.text.trim();
    if (idNumber.isNotEmpty) {
      await firestore.saveIdentity(me.uid,
          idType: _idType, idNumber: idNumber);
    }

    final request = BloodRequest(
      id: '',
      requesterId: me.uid,
      requesterName: me.name,
      bloodGroup: _bloodGroup,
      hospitalName: _hospital.text.trim(),
      address: _address.text.trim(),
      area: _district!,
      patientCondition: _patientCondition,
      unitsNeeded: _units,
      urgency: _urgency,
      location: _location,
    );
    await firestore.createRequest(request);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Request posted — nearby donors are being notified.')));
    Navigator.of(context).pop();
  }

  /// Hospital name input with area-aware suggestions from the directory.
  /// Free text still works for hospitals not in the list.
  Widget _buildHospitalField() {
    final hospitals =
        ref.watch(hospitalsProvider).value ?? const <Hospital>[];
    return LayoutBuilder(
      builder: (context, constraints) => RawAutocomplete<Hospital>(
        textEditingController: _hospital,
        focusNode: _hospitalFocus,
        displayStringForOption: (h) => h.name,
        optionsBuilder: (value) => _hospitalMatches(hospitals, value.text),
        onSelected: (h) => setState(() {
          // Fill location from the picked hospital.
          if (h.division.isNotEmpty &&
              BdLocations.divisionNames.contains(h.division)) {
            _division = h.division;
            _district = h.district;
          }
          if (_area.text.trim().isEmpty && h.area.isNotEmpty) {
            _area.text = h.area;
          }
          // Coordinates drive proximity matching. The hospital's own position
          // is the right centre for the search — not the requester's phone,
          // which is often somewhere else entirely (home, office, in transit).
          _location = (h.lat != null && h.lng != null)
              ? GeoPoint(h.lat!, h.lng!)
              : null;
        }),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: constraints.maxWidth,
              height: (options.length * 64.0).clamp(64.0, 260.0),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: options.length,
                itemBuilder: (_, i) {
                  final h = options.elementAt(i);
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      h.hasBloodBank
                          ? Icons.bloodtype
                          : Icons.local_hospital_outlined,
                      color:
                          h.hasBloodBank ? Colors.red : Colors.blueGrey,
                    ),
                    title: Text(h.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '${h.area.isNotEmpty ? "${h.area} • " : ""}'
                        '${h.district} • ${h.type}'
                        '${h.hasBloodBank ? " • Blood bank" : ""}'),
                    onTap: () => onSelected(h),
                  );
                },
              ),
            ),
          ),
        ),
        fieldViewBuilder:
            (context, controller, focusNode, onFieldSubmitted) =>
                TextFormField(
          controller: controller,
          focusNode: focusNode,
          decoration: const InputDecoration(
              labelText: 'Hospital name',
              hintText: 'Pick from the list or type any hospital',
              prefixIcon: Icon(Icons.local_hospital_outlined),
              border: OutlineInputBorder()),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Required' : null,
          onFieldSubmitted: (_) => onFieldSubmitted(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Request blood')),
      body: me == null
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: ListView(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _bloodGroup,
                      decoration: const InputDecoration(
                          labelText: 'Blood group needed',
                          border: OutlineInputBorder()),
                      items: BloodCompatibility.allGroups
                          .map((g) =>
                              DropdownMenuItem(value: g, child: Text(g)))
                          .toList(),
                      onChanged: (v) => setState(() => _bloodGroup = v!),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _area,
                      decoration: const InputDecoration(
                          labelText: 'Area / locality (optional)',
                          hintText: 'e.g. Mirpur, Dhanmondi, Uttara',
                          helperText:
                              'Type an area to list its public & private hospitals',
                          prefixIcon: Icon(Icons.place_outlined),
                          border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    _buildHospitalField(),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _address,
                      maxLines: 2,
                      maxLength: 160,
                      decoration: const InputDecoration(
                          labelText: 'Hospital address / ward',
                          hintText:
                              'e.g. Ward 7, 2nd floor, Secretariat Road, Shahbag',
                          helperText: 'Helps donors find the patient quickly',
                          border: OutlineInputBorder()),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _division,
                      decoration: const InputDecoration(
                          labelText: 'Division', border: OutlineInputBorder()),
                      items: BdLocations.divisionNames
                          .map((d) =>
                              DropdownMenuItem(value: d, child: Text(d)))
                          .toList(),
                      onChanged: (v) => setState(() {
                        _division = v!;
                        _district = null;
                      }),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_division),
                      initialValue: _district,
                      decoration: const InputDecoration(
                          labelText: 'District (where the hospital is)',
                          helperText: 'Donors are matched by district',
                          border: OutlineInputBorder()),
                      items: BdLocations.districtsOf(_division)
                          .map((d) =>
                              DropdownMenuItem(value: d, child: Text(d)))
                          .toList(),
                      onChanged: (v) => setState(() => _district = v),
                      validator: (v) => v == null ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _reason,
                      decoration: const InputDecoration(
                          labelText: 'Reason for blood',
                          border: OutlineInputBorder()),
                      items: BdLocations.requestReasons
                          .map((r) =>
                              DropdownMenuItem(value: r, child: Text(r)))
                          .toList(),
                      onChanged: (v) => setState(() => _reason = v),
                      validator: (v) => v == null ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _reasonDetails,
                      maxLines: 2,
                      maxLength: 200,
                      decoration: const InputDecoration(
                          labelText: 'Details (optional)',
                          hintText: 'e.g. needed by 6 PM today, ICU patient',
                          border: OutlineInputBorder()),
                      validator: (v) => (_reason == 'Other' &&
                              (v == null || v.trim().isEmpty))
                          ? 'Please describe the reason'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Text('Units: '),
                        Expanded(
                          child: Slider(
                            value: _units.toDouble(),
                            min: 1,
                            max: 6,
                            divisions: 5,
                            label: '$_units',
                            onChanged: (v) =>
                                setState(() => _units = v.round()),
                          ),
                        ),
                        Text('$_units'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<RequestUrgency>(
                      initialValue: _urgency,
                      decoration: const InputDecoration(
                          labelText: 'Urgency', border: OutlineInputBorder()),
                      items: RequestUrgency.values
                          .map((u) => DropdownMenuItem(
                              value: u, child: Text(u.name)))
                          .toList(),
                      onChanged: (v) => setState(() => _urgency = v!),
                    ),
                    const SizedBox(height: 8),
                    // Safety: requester identity. Required once; stored in the
                    // client-unreadable private doc, never on the public request.
                    if (!me.verificationSubmitted) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _idType,
                              decoration: const InputDecoration(
                                  labelText: 'ID type',
                                  border: OutlineInputBorder()),
                              items: BdLocations.identityDocTypes
                                  .map((t) => DropdownMenuItem(
                                      value: t, child: Text(t)))
                                  .toList(),
                              onChanged: (v) => setState(() => _idType = v!),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _idNumber,
                              decoration: const InputDecoration(
                                  labelText: 'Your ID number',
                                  hintText:
                                      'NID / passport / birth certificate no.',
                                  border: OutlineInputBorder()),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? 'Required for safety'
                                      : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'One-time safety check — stored securely, visible to '
                        'no one, and never attached to the public request.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ] else
                      Row(
                        children: [
                          const Icon(Icons.verified_user,
                              size: 16, color: Colors.green),
                          const SizedBox(width: 6),
                          Text('Identity on file — no ID needed.',
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      icon: const Icon(Icons.notifications_active),
                      onPressed: _saving ? null : () => _submit(me),
                      label: _saving
                          ? const Text('Posting...')
                          : const Text('Post & notify donors'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
