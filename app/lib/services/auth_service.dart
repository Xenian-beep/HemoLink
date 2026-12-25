import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Wraps Firebase Phone-OTP authentication.
///
/// Flow:
///   1. startPhoneVerification(phone) -> Firebase sends an SMS code.
///      On Android it may auto-verify; otherwise you get a verificationId.
///   2. verifyOtp(verificationId, smsCode) -> signs the user in.
///
/// On web, `verifyPhoneNumber` is unavailable; we use `signInWithPhoneNumber`
/// (reCAPTCHA-backed) and keep the [ConfirmationResult] to finish sign-in.
class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Pending web sign-in (web only; null on mobile).
  ConfirmationResult? _webConfirmation;

  User? get currentUser => _auth.currentUser;
  Stream<User?> authStateChanges() => _auth.authStateChanges();

  /// Kicks off OTP. Callbacks let the UI react without knowing Firebase types.
  Future<void> startPhoneVerification({
    required String phoneNumber, // E.164, e.g. +8801XXXXXXXXX
    required void Function(String verificationId) onCodeSent,
    required void Function(String message) onError,
    void Function(UserCredential credential)? onAutoVerified,
  }) async {
    if (kIsWeb) {
      try {
        _webConfirmation = await _auth.signInWithPhoneNumber(phoneNumber);
        onCodeSent(_webConfirmation!.verificationId);
      } on FirebaseAuthException catch (e) {
        onError(e.message ?? 'Verification failed.');
      }
      return;
    }

    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (PhoneAuthCredential cred) async {
        final result = await _auth.signInWithCredential(cred);
        onAutoVerified?.call(result);
      },
      verificationFailed: (FirebaseAuthException e) {
        onError(e.message ?? 'Verification failed.');
      },
      codeSent: (String verificationId, int? resendToken) {
        onCodeSent(verificationId);
      },
      codeAutoRetrievalTimeout: (String verificationId) {},
    );
  }

  /// Completes sign-in with the SMS code the user typed.
  Future<UserCredential> verifyOtp({
    required String verificationId,
    required String smsCode,
  }) {
    final webConfirmation = _webConfirmation;
    if (kIsWeb && webConfirmation != null) {
      return webConfirmation.confirm(smsCode);
    }
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    );
    return _auth.signInWithCredential(credential);
  }

  Future<void> signOut() => _auth.signOut();
}
