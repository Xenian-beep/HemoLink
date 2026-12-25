import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_user.dart';
import '../../providers.dart';
import '../../services/location_service.dart';
import '../../utils/bd_locations.dart';
import '../../utils/blood_compatibility.dart';

/// Donor registration. Shown right after first sign-in (AuthGate) and
/// reachable any time from the Donors tab / Profile tab to update the entry.
/// Saving writes users/{uid} — the donor registry Cloud Functions match
/// against. NID is NOT collected here — it's an optional later step for the
/// "verified" badge, stored in the client-unreadable private doc.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _idNumber = TextEditingController();
  String _bloodGroup = BloodCompatibility.allGroups.first;
  String _division = BdLocations.divisionNames.first;
  String? _district;
  String _idType = BdLocations.identityDocTypes.first;
  bool _isAvailable = true;
  bool _saving = false;
  AppUser? _existing;

  /// Optional precise location. Null = match me by district only.
  GeoPoint? _location;
  bool _locating = false;
  String? _locationNote;

  /// Per-channel alert consent. Push/SMS default on, WhatsApp/voice off —
  /// same defaults the server applies in functions/lib/channels.js.
  final Map<String, bool> _channels = {
    'push': true,
    'sms': true,
    'whatsapp': false,
    'voice': false,
  };

  /// Identity already on file → the ID field becomes optional (fill to replace).
  bool get _idOnFile => _existing?.verificationSubmitted ?? false;

  @override
  void initState() {
    super.initState();
    // Editing an existing registration: prefill every field.
    final me = ref.read(currentUserProvider).value;
    if (me != null) {
      _existing = me;
      _name.text = me.name;
      if (BloodCompatibility.allGroups.contains(me.bloodGroup)) {
        _bloodGroup = me.bloodGroup;
      }
      final div = BdLocations.divisionOfDistrict(me.area);
      if (div != null) {
        _division = div;
        _district = me.area;
      }
      _isAvailable = me.isAvailable;
      _location = me.location;
      if (me.location != null) _locationNote = 'Saved location on file.';
      for (final k in _channels.keys.toList()) {
        _channels[k] = me.acceptsChannel(k);
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _idNumber.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locationNote = null;
    });
    final result = await LocationService.current();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _location = result.point;
      _locationNote = result.ok
          ? 'Location captured — you will be alerted by real distance.'
          : result.error;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = ref.read(authStateProvider).value;
    if (auth == null) return;

    setState(() => _saving = true);
    final user = AppUser(
      uid: auth.uid,
      name: _name.text.trim(),
      phone: auth.phoneNumber ?? _existing?.phone ?? '',
      bloodGroup: _bloodGroup,
      area: _district!,
      isAvailable: _isAvailable,
      lastDonationDate: _existing?.lastDonationDate,
      location: _location,
      alertChannels: _channels,
    );
    final firestore = ref.read(firestoreServiceProvider);
    await firestore.saveProfile(user);
    // Safety record: address + identity document go to the client-unreadable
    // private doc — never into the public registry entry.
    final idNumber = _idNumber.text.trim();
    await firestore.saveIdentity(
      auth.uid,
      address: _address.text.trim(),
      idType: idNumber.isEmpty ? null : _idType,
      idNumber: idNumber.isEmpty ? null : idNumber,
    );
    // Register for push now that a registry entry exists.
    await ref.read(fcmServiceProvider).init(auth.uid);

    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      // Opened from Donors/Profile tab — go back with a confirmation.
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_existing == null
              ? 'You are registered as a donor.'
              : 'Donor profile updated.')));
      nav.pop();
    }
    // Otherwise (first sign-in): AuthGate re-reads currentUserProvider
    // and routes to Home.
  }

  @override
  Widget build(BuildContext context) {
    final isNew = _existing == null;
    return Scaffold(
      appBar: AppBar(
          title: Text(isNew ? 'Register as a donor' : 'Update donor profile')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text(
                isNew
                    ? 'Join the donor registry — when a compatible patient '
                        'near you needs blood, active donors are alerted '
                        'instantly. Your number is never shown in the '
                        'registry; you share it only by accepting a request.'
                    : 'Your registry entry — donors are matched by blood '
                        'group and district.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Full name', border: OutlineInputBorder()),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _bloodGroup,
                decoration: const InputDecoration(
                    labelText: 'Blood group', border: OutlineInputBorder()),
                items: BloodCompatibility.allGroups
                    .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                    .toList(),
                onChanged: (v) => setState(() => _bloodGroup = v!),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _division,
                decoration: const InputDecoration(
                    labelText: 'Division', border: OutlineInputBorder()),
                items: BdLocations.divisionNames
                    .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                    .toList(),
                onChanged: (v) => setState(() {
                  _division = v!;
                  _district = null; // old district may not be in new division
                }),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey(_division),
                initialValue: _district,
                decoration: const InputDecoration(
                    labelText: 'District',
                    hintText: 'Where you can donate',
                    border: OutlineInputBorder()),
                items: BdLocations.districtsOf(_division)
                    .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                    .toList(),
                onChanged: (v) => setState(() => _district = v),
                validator: (v) => v == null ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _address,
                maxLines: 2,
                maxLength: 160,
                decoration: const InputDecoration(
                    labelText: 'Address',
                    hintText: 'e.g. House 12, Road 5, Mirpur-10, Dhaka',
                    helperText: 'Kept private — never shown in the registry',
                    border: OutlineInputBorder()),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 8),
              // Safety: identity document. Stored server-side only
              // (users/{uid}/private) — no client, admin panel included,
              // can ever read it back.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _idType,
                      decoration: const InputDecoration(
                          labelText: 'ID type', border: OutlineInputBorder()),
                      items: BdLocations.identityDocTypes
                          .map((t) =>
                              DropdownMenuItem(value: t, child: Text(t)))
                          .toList(),
                      onChanged: (v) => setState(() => _idType = v!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _idNumber,
                      decoration: InputDecoration(
                          labelText: _idOnFile
                              ? 'ID number (on file)'
                              : 'ID number',
                          hintText: _idOnFile
                              ? 'Already submitted — fill to replace'
                              : 'NID / passport / birth certificate no.',
                          border: const OutlineInputBorder()),
                      validator: (v) => (!_idOnFile &&
                              (v == null || v.trim().isEmpty))
                          ? 'Required for safety'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Your address and ID are stored securely for safety review '
                'only — no other user can ever see them.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available to donate'),
                subtitle: const Text(
                    'Active donors get alerts for compatible requests nearby'),
                value: _isAvailable,
                onChanged: (v) => setState(() => _isAvailable = v),
              ),

              const Divider(height: 32),
              Text('Location (optional)',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'Sharing your location lets us alert you by real distance instead '
                'of by district. Skipping it is fine — you stay in the registry '
                'either way. Your coordinates are never shown to other users.',
                style: TextStyle(fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton.icon(
                    icon: _locating
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location),
                    label: Text(_location == null
                        ? 'Use my location'
                        : 'Update location'),
                    onPressed: _locating ? null : _useMyLocation,
                  ),
                  if (_location != null) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => setState(() {
                        _location = null;
                        _locationNote = 'Location cleared — matching by district.';
                      }),
                      child: const Text('Remove'),
                    ),
                  ],
                ],
              ),
              if (_locationNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(_locationNote!,
                      style: TextStyle(
                        fontSize: 12,
                        color: _location == null
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.primary,
                      )),
                ),

              const Divider(height: 32),
              Text('How should we alert you?',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'App notifications are free. SMS, WhatsApp and calls are used '
                'only for emergencies and only if you allow them here.',
                style: TextStyle(fontSize: 13, height: 1.35),
              ),
              for (final entry in const [
                ['push', 'App notification', 'Free, instant'],
                ['sms', 'SMS', 'Works without the app open'],
                ['whatsapp', 'WhatsApp', 'Emergency alerts only'],
                ['voice', 'Phone call', 'Critical emergencies only'],
              ])
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(entry[1]),
                  subtitle: Text(entry[2]),
                  value: _channels[entry[0]] ?? false,
                  onChanged: (v) => setState(() => _channels[entry[0]] = v),
                ),

              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.bloodtype),
                onPressed: _saving ? null : _save,
                label: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(isNew ? 'Register as a donor' : 'Save changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
