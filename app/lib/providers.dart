import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/app_user.dart';
import 'models/blood_bank.dart';
import 'models/hospital.dart';
import 'services/auth_service.dart';
import 'services/blood_bank_service.dart';
import 'services/fcm_service.dart';
import 'services/firestore_service.dart';
import 'services/functions_service.dart';
import 'services/hospital_service.dart';

// ---- Services ----
final authServiceProvider = Provider<AuthService>((ref) => AuthService());

final firestoreServiceProvider =
    Provider<FirestoreService>((ref) => FirestoreService());

final fcmServiceProvider = Provider<FcmService>(
    (ref) => FcmService(ref.watch(firestoreServiceProvider)));

final hospitalServiceProvider =
    Provider<HospitalService>((ref) => HospitalService());

final functionsServiceProvider =
    Provider<FunctionsService>((ref) => FunctionsService());

/// Loads the hospital directory once (Firestore, else bundled asset).
final hospitalsProvider = FutureProvider<List<Hospital>>(
    (ref) => ref.watch(hospitalServiceProvider).loadHospitals());

final bloodBankServiceProvider =
    Provider<BloodBankService>((ref) => BloodBankService());

// ---- Auth state ----
/// Emits the signed-in FirebaseUser, or null when logged out.
final authStateProvider = StreamProvider<User?>(
    (ref) => ref.watch(authServiceProvider).authStateChanges());

// ---- Current user profile ----
/// The AppUser profile for the signed-in uid, or null if not created yet.
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final auth = ref.watch(authStateProvider).value;
  if (auth == null) return Stream.value(null);
  return ref.watch(firestoreServiceProvider).watchUser(auth.uid);
});

/// The signed-in account's own blood bank registration, if any.
final myBloodBankProvider = StreamProvider<BloodBank?>((ref) {
  final auth = ref.watch(authStateProvider).value;
  if (auth == null) return Stream.value(null);
  return ref.watch(bloodBankServiceProvider).watchMine(auth.uid);
});
