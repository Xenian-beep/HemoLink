/// Bangladesh administrative areas (8 divisions, 64 districts) and the
/// standard reasons for a blood request.
///
/// Donor matching (functions/index.js) filters donors with
/// `where('area', '==', request.area)`, so profiles and requests must use the
/// SAME spelling of the district. These lists are that single source of truth
/// (mirrored for the website in website/js/bd-data.js).
class BdLocations {
  static const Map<String, List<String>> divisions = {
    'Dhaka': [
      'Dhaka', 'Faridpur', 'Gazipur', 'Gopalganj', 'Kishoreganj', 'Madaripur',
      'Manikganj', 'Munshiganj', 'Narayanganj', 'Narsingdi', 'Rajbari',
      'Shariatpur', 'Tangail',
    ],
    'Chattogram': [
      'Bandarban', 'Brahmanbaria', 'Chandpur', 'Chattogram', 'Cumilla',
      "Cox's Bazar", 'Feni', 'Khagrachhari', 'Lakshmipur', 'Noakhali',
      'Rangamati',
    ],
    'Rajshahi': [
      'Bogura', 'Chapainawabganj', 'Joypurhat', 'Naogaon', 'Natore', 'Pabna',
      'Rajshahi', 'Sirajganj',
    ],
    'Khulna': [
      'Bagerhat', 'Chuadanga', 'Jashore', 'Jhenaidah', 'Khulna', 'Kushtia',
      'Magura', 'Meherpur', 'Narail', 'Satkhira',
    ],
    'Barishal': [
      'Barguna', 'Barishal', 'Bhola', 'Jhalokathi', 'Patuakhali', 'Pirojpur',
    ],
    'Sylhet': [
      'Habiganj', 'Moulvibazar', 'Sunamganj', 'Sylhet',
    ],
    'Rangpur': [
      'Dinajpur', 'Gaibandha', 'Kurigram', 'Lalmonirhat', 'Nilphamari',
      'Panchagarh', 'Rangpur', 'Thakurgaon',
    ],
    'Mymensingh': [
      'Jamalpur', 'Mymensingh', 'Netrokona', 'Sherpur',
    ],
  };

  static List<String> get divisionNames => divisions.keys.toList();

  static List<String> districtsOf(String division) =>
      divisions[division] ?? const [];

  /// Every district across all divisions, A→Z (e.g. the donor registry's
  /// district filter when no division is chosen).
  static List<String> get allDistricts =>
      divisions.values.expand((d) => d).toList()..sort();

  /// Find the division a district belongs to (used to prefill dropdowns from
  /// an existing free-text profile area).
  static String? divisionOfDistrict(String district) {
    for (final e in divisions.entries) {
      if (e.value.contains(district)) return e.key;
    }
    return null;
  }

  /// Identity documents accepted for the safety check at donor registration
  /// and request creation. Stored ONLY in users/{uid}/private (never
  /// client-readable, never in public docs).
  static const List<String> identityDocTypes = [
    'NID',
    'Passport',
    'Birth certificate',
  ];

  /// Why the blood is needed. Shown as a required dropdown when creating a
  /// request; "Other" lets the requester type the reason in the details field.
  static const List<String> requestReasons = [
    'Surgery / operation',
    'Accident / injury',
    'Childbirth (delivery)',
    'Thalassemia',
    'Dengue / severe fever',
    'Cancer treatment',
    'Kidney disease / dialysis',
    'Anemia',
    'Heart surgery',
    'Other',
  ];
}
