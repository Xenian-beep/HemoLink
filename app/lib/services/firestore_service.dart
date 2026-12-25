import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/app_user.dart';
import '../models/blood_request.dart';

/// All Firestore reads/writes the app needs for Phase 1.
class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('requests');

  // ---- Profile ----
  Future<AppUser?> getUser(String uid) async {
    final doc = await _users.doc(uid).get();
    if (!doc.exists) return null;
    return AppUser.fromDoc(doc);
  }

  Stream<AppUser?> watchUser(String uid) =>
      _users.doc(uid).snapshots().map((d) => d.exists ? AppUser.fromDoc(d) : null);

  /// Create/update the public profile (rules block credits/verifiedBadge).
  Future<void> saveProfile(AppUser user) =>
      _users.doc(user.uid).set(user.toProfileMap(), SetOptions(merge: true));

  Future<void> setAvailability(String uid, bool available) =>
      _users.doc(uid).update({'isAvailable': available});

  // ---- Donor registry ----
  /// All registered donors, optionally narrowed by blood group and district.
  /// Equality-only filters, so no composite index is needed. Phone numbers are
  /// in the docs but MUST stay out of list UIs (see firestore.rules) — contact
  /// is shared only when a donor accepts a request.
  Stream<List<AppUser>> watchDonors({String? bloodGroup, String? district}) {
    Query<Map<String, dynamic>> q = _users;
    if (bloodGroup != null) q = q.where('bloodGroup', isEqualTo: bloodGroup);
    if (district != null) q = q.where('area', isEqualTo: district);
    return q
        .limit(300)
        .snapshots()
        .map((s) => s.docs.map(AppUser.fromDoc).toList());
  }

  Future<void> updateFcmToken(String uid, String token) =>
      _users.doc(uid).set({'fcmToken': token}, SetOptions(merge: true));

  /// Identity on file (NID / passport / birth certificate) + home address,
  /// stored in the client-unreadable private subcollection — collected at
  /// donor registration and at request creation as a safety measure.
  /// NEVER copied into public docs; requests/registry only see the
  /// verificationSubmitted flag.
  Future<void> saveIdentity(
    String uid, {
    String? idType, // 'NID' | 'Passport' | 'Birth certificate'
    String? idNumber,
    String? address,
  }) async {
    await _users.doc(uid).collection('private').doc('id').set({
      if (idType != null) 'idType': idType,
      if (idNumber != null) 'idNumber': idNumber,
      if (address != null) 'address': address,
      'submittedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (idNumber != null && idNumber.isNotEmpty) {
      await _users
          .doc(uid)
          .set({'verificationSubmitted': true}, SetOptions(merge: true));
    }
  }

  /// Store NID in the client-unreadable private subcollection.
  /// (Writable by owner, never readable by any client — see firestore.rules.)
  /// Also flags the public profile as "verification pending" so the user sees
  /// status without exposing the NID itself. The verified badge is granted only
  /// by a Cloud Function / admin after review.
  Future<void> saveNid(String uid, String nidNumber, DateTime dob) async {
    await _users.doc(uid).collection('private').doc('id').set({
      'nidNumber': nidNumber,
      'dob': Timestamp.fromDate(dob),
      'submittedAt': FieldValue.serverTimestamp(),
    });
    await _users.doc(uid).set(
        {'verificationSubmitted': true}, SetOptions(merge: true));
  }

  /// Record that the donor just donated — resets the ~90-day eligibility clock.
  Future<void> recordDonation(String uid, DateTime when) =>
      _users.doc(uid).set(
          {'lastDonationDate': Timestamp.fromDate(when), 'isAvailable': false},
          SetOptions(merge: true));

  // ---- Requests ----
  Future<String> createRequest(BloodRequest request) async {
    final ref = await _requests.add(request.toMap());
    return ref.id;
  }

  /// Open requests, newest first (feed shown to donors).
  Stream<List<BloodRequest>> watchOpenRequests() => _requests
      .where('status', isEqualTo: RequestStatus.open.name)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(BloodRequest.fromDoc).toList());

  /// Requests created by a given user (their history).
  Stream<List<BloodRequest>> watchMyRequests(String uid) => _requests
      .where('requesterId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(BloodRequest.fromDoc).toList());

  Future<void> updateRequestStatus(String id, RequestStatus status) =>
      _requests.doc(id).update({'status': status.name});

  // ---- Donor responses (requester live board, FR-3.4) ----

  /// Donor accepts a request: recorded at requests/{id}/responses/{donorUid}.
  /// Creating this doc triggers a Cloud Function that notifies the requester.
  /// The donor consents to sharing their contact by accepting.
  Future<void> acceptRequest(BloodRequest request, AppUser donor) =>
      _requests.doc(request.id).collection('responses').doc(donor.uid).set({
        'donorId': donor.uid,
        'donorName': donor.name,
        'donorPhone': donor.phone,
        'bloodGroup': donor.bloodGroup,
        'status': 'accepted',
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// Live list of donors who accepted a request, oldest first.
  Stream<List<Map<String, dynamic>>> watchResponses(String requestId) =>
      _requests
          .doc(requestId)
          .collection('responses')
          .orderBy('createdAt')
          .snapshots()
          .map((s) => s.docs.map((d) => d.data()).toList());
}
