import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';

/// Optional identity verification. Collects NID + DOB to earn a "verified"
/// badge. The NID is written to the client-unreadable private subcollection
/// (see firestore.rules) and is NEVER shown to other users. Using the app does
/// not require this — it only grants a trust badge.
class NidVerificationScreen extends ConsumerStatefulWidget {
  const NidVerificationScreen({super.key});

  @override
  ConsumerState<NidVerificationScreen> createState() =>
      _NidVerificationScreenState();
}

class _NidVerificationScreenState
    extends ConsumerState<NidVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nid = TextEditingController();
  DateTime? _dob;
  bool _consent = false;
  bool _saving = false;

  @override
  void dispose() {
    _nid.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 20),
      firstDate: DateTime(now.year - 70),
      lastDate: DateTime(now.year - 18), // donors must be 18+
      helpText: 'Date of birth (18+)',
    );
    if (picked != null) setState(() => _dob = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_dob == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select your date of birth.')));
      return;
    }
    final uid = ref.read(authStateProvider).value?.uid;
    if (uid == null) return;

    setState(() => _saving = true);
    await ref
        .read(firestoreServiceProvider)
        .saveNid(uid, _nid.text.trim(), _dob!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Submitted. Verification is pending review.')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;

    if (me?.verifiedBadge == true) {
      return Scaffold(
        appBar: AppBar(title: const Text('Verification')),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.verified, color: Colors.blue, size: 64),
              SizedBox(height: 12),
              Text('You are a verified donor.'),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Get verified')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              if (me?.verificationSubmitted == true)
                const Card(
                  color: Color(0xFFFFF3E0),
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'Your verification is pending review. You can resubmit if needed.'),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'Why we ask: verification adds a trust badge so patients know '
                'you are a genuine donor. Your NID is encrypted, stored '
                'privately, and never shown to anyone.',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nid,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'NID / Passport number',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 6) ? 'Enter a valid ID' : null,
              ),
              const SizedBox(height: 16),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                  side: const BorderSide(color: Colors.grey),
                ),
                title: Text(_dob == null
                    ? 'Select date of birth'
                    : 'DOB: ${_dob!.toLocal().toString().split(" ").first}'),
                trailing: const Icon(Icons.calendar_today),
                onTap: _pickDob,
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                    'I consent to my ID being used for verification only.'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: (_saving || !_consent) ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Submit for verification'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
