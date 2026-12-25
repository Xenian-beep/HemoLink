import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/blood_bank.dart';

/// Reads and writes for the `bloodBanks` collection.
class BloodBankService {
  static const String collection = 'bloodBanks';

  CollectionReference<Map<String, dynamic>> get _banks =>
      FirebaseFirestore.instance.collection(collection);

  /// The bank registered by this account, or null if there is none.
  Stream<BloodBank?> watchMine(String uid) => _banks
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? BloodBank.fromDoc(d) : null);

  Future<void> register(BloodBank bank) =>
      _banks.doc(bank.ownerId).set(bank.toRegistrationMap());

  Future<void> delete(String ownerId) => _banks.doc(ownerId).delete();
}
