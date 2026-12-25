/// A blood bank listed in HemoLink (Firestore collection `bloodBanks`).
class BloodBank {
  const BloodBank({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.district,
    this.status = 'pending',
    this.availability = const {},
    this.updatedAt,
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final String district;

  /// `pending`, `approved` or `rejected`. Only an admin may change it.
  final String status;

  /// Blood group to availability, e.g. {'A+': true}.
  final Map<String, bool> availability;
  final DateTime? updatedAt;
}
