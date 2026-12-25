import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import 'otp_screen.dart';

/// Step 1 of auth: user enters their Bangladesh phone number.
class PhoneLoginScreen extends ConsumerStatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  ConsumerState<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends ConsumerState<PhoneLoginScreen> {
  final _controller = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final raw = _controller.text.trim();
    // Normalise a local BD number (01XXXXXXXXX) to E.164 (+8801XXXXXXXXX).
    String phone = raw;
    if (raw.startsWith('01')) phone = '+88$raw';
    if (!phone.startsWith('+')) {
      setState(() => _error = 'Enter a valid number, e.g. 01XXXXXXXXX');
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    await ref.read(authServiceProvider).startPhoneVerification(
          phoneNumber: phone,
          onCodeSent: (verificationId) {
            if (!mounted) return;
            setState(() => _sending = false);
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) =>
                  OtpScreen(verificationId: verificationId, phone: phone),
            ));
          },
          onError: (message) {
            if (!mounted) return;
            setState(() {
              _sending = false;
              _error = message;
            });
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset('assets/hemolink_logo.png', height: 110),
              const SizedBox(height: 12),
              const Text('HemoLink',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('রক্ত দিন, জীবন বাঁচান',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16)),
              const SizedBox(height: 4),
              const Text('Sign in with your phone number',
                  textAlign: TextAlign.center),
              const SizedBox(height: 32),
              TextField(
                controller: _controller,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: '01XXXXXXXXX',
                  prefixIcon: Icon(Icons.phone),
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _sending ? null : _sendCode,
                child: _sending
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Send OTP'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
