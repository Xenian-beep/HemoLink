import 'package:cloud_firestore/cloud_firestore.dart';

/// A blood bank listed in HemoLink: `bloodBanks/{ownerId}` (one per account).
class BloodBank {
  const BloodBank({
    required this.ownerId,
    required this.name,
    required this.phone,
    required this.address,
    required this.district,
    this.location,
    this.status = 'pending',
    this.availability = const {},
    this.updatedAt,
  });

  final String ownerId;
  final String name;
  final String phone;
  final String address;
  final String district;
  final GeoPoint? location;

  /// `pending`, `approved` or `rejected`. Only an admin may change it.
  final String status;

  /// Blood group to availability, e.g. {'A+': true}.
  final Map<String, bool> availability;
  final DateTime? updatedAt;

  /// The fields a new registration may write (mirrored in firestore.rules).
  Map<String, dynamic> toRegistrationMap() => {
        'ownerId': ownerId,
        'name': name,
        'phone': phone,
        'address': address,
        'district': district,
        if (location != null) 'location': location,
        'status': 'pending',
        'availability': <String, bool>{},
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory BloodBank.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return BloodBank(
      ownerId: doc.id,
      name: d['name'] ?? '',
      phone: d['phone'] ?? '',
      address: d['address'] ?? '',
      district: d['district'] ?? '',
      location: d['location'] as GeoPoint?,
      status: d['status'] ?? 'pending',
      availability: Map<String, bool>.from(d['availability'] ?? const {}),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
