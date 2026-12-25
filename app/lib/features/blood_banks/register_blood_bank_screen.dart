import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/blood_bank.dart';
import '../../providers.dart';
import '../../services/location_service.dart';
import '../../utils/bd_locations.dart';

/// Registers a blood bank as pending. If this account already has one, shows
/// its status instead.
class RegisterBloodBankScreen extends ConsumerStatefulWidget {
  const RegisterBloodBankScreen({super.key});

  @override
  ConsumerState<RegisterBloodBankScreen> createState() =>
      _RegisterBloodBankScreenState();
}

class _RegisterBloodBankScreenState
    extends ConsumerState<RegisterBloodBankScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  String? _district;
  GeoPoint? _location;
  String? _locationNote;
  bool _locating = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    final result = await LocationService.current();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _location = result.point;
      _locationNote = result.ok ? 'Location captured.' : result.error;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = ref.read(authStateProvider).value;
    if (auth == null) return;

    setState(() => _saving = true);
    try {
      await ref.read(bloodBankServiceProvider).register(BloodBank(
            ownerId: auth.uid,
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            address: _address.text.trim(),
            district: _district!,
            location: _location,
          ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not register: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(BloodBank bank) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete registration?'),
        content: Text('${bank.name} will be removed. To list it again you '
            'must register and be approved again.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(bloodBankServiceProvider).delete(bank.ownerId);
      messenger.showSnackBar(
          const SnackBar(content: Text('Registration deleted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not delete: $e')));
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  InputDecoration _decoration(String label) =>
      InputDecoration(labelText: label, border: const OutlineInputBorder());

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(myBloodBankProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Register blood bank')),
      body: mine.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (bank) => bank == null ? _form() : _status(bank),
      ),
    );
  }

  Widget _status(BloodBank bank) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          ListTile(
            leading: const Icon(Icons.local_hospital),
            title: Text(bank.name),
            subtitle: Text('${bank.address}, ${bank.district}\n${bank.phone}'),
            isThreeLine: true,
          ),
          Chip(label: Text('Status: ${bank.status}')),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => _delete(bank),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete registration'),
          ),
        ],
      );

  Widget _form() => Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text('An administrator checks each registration before the '
                'bank is listed publicly.'),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              maxLength: 120,
              decoration: _decoration('Blood bank name'),
              validator: _required,
            ),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: _decoration('Contact number'),
              validator: (v) =>
                  RegExp(r'^[+0-9 \-]{6,20}$').hasMatch(v?.trim() ?? '')
                      ? null
                      : 'Enter a valid phone number',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _address,
              maxLength: 200,
              decoration: _decoration('Address'),
              validator: _required,
            ),
            DropdownButtonFormField<String>(
              initialValue: _district,
              decoration: _decoration('District'),
              items: BdLocations.allDistricts
                  .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                  .toList(),
              onChanged: (v) => _district = v,
              validator: (v) => v == null ? 'Required' : null,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _locating ? null : _useMyLocation,
              icon: const Icon(Icons.my_location),
              label: Text(_locating
                  ? 'Getting location...'
                  : 'Use my location (optional, only if you are at the bank)'),
            ),
            if (_locationNote != null) Text(_locationNote!),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? 'Submitting...' : 'Submit for approval'),
            ),
          ],
        ),
      );
}
