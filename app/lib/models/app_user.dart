import 'package:cloud_firestore/cloud_firestore.dart';

/// Public user profile stored at users/{uid}.
/// NID/DOB live in the client-unreadable users/{uid}/private subcollection.
class AppUser {
  final String uid;
  final String name;
  final String phone;
  final String bloodGroup;
  final String area; // coarse location (district/area) for matching
  final bool isAvailable; // donor currently willing to be alerted
  final bool verifiedBadge; // set only by Cloud Function
  final bool verificationSubmitted; // user submitted NID, awaiting review
  final int credits; // set only by Cloud Function
  final DateTime? lastDonationDate;
  final String? fcmToken;

  /// Optional precise coordinates for proximity matching. When null the donor
  /// still matches on [area], so declining location never removes them from
  /// the registry. The matching `geohash` is derived server-side — the client
  /// must never write it (firestore.rules rejects the attempt).
  final GeoPoint? location;

  /// Which channels this donor accepts alerts on. Missing keys fall back to the
  /// server defaults in functions/lib/channels.js (push + SMS on, WhatsApp and
  /// voice off until explicitly enabled).
  final Map<String, bool> alertChannels;

  const AppUser({
    required this.uid,
    required this.name,
    required this.phone,
    required this.bloodGroup,
    required this.area,
    this.isAvailable = true,
    this.verifiedBadge = false,
    this.verificationSubmitted = false,
    this.credits = 0,
    this.lastDonationDate,
    this.fcmToken,
    this.location,
    this.alertChannels = const {},
  });

  /// True when this donor accepts [channel]; mirrors CHANNEL_DEFAULTS server-side.
  bool acceptsChannel(String channel) =>
      alertChannels[channel] ??
      const {'push': true, 'sms': true, 'whatsapp': false, 'voice': false}[channel] ??
      false;

  /// Days until this donor is eligible again (0 = eligible now). ~90-day rule.
  int get daysUntilEligible {
    if (lastDonationDate == null) return 0;
    final next = lastDonationDate!.add(const Duration(days: 90));
    final diff = next.difference(DateTime.now()).inDays;
    return diff > 0 ? diff : 0;
  }

  bool get isEligibleToDonate => daysUntilEligible == 0;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return AppUser(
      uid: doc.id,
      name: d['name'] ?? '',
      phone: d['phone'] ?? '',
      bloodGroup: d['bloodGroup'] ?? '',
      area: d['area'] ?? '',
      isAvailable: d['isAvailable'] ?? true,
      verifiedBadge: d['verifiedBadge'] ?? false,
      verificationSubmitted: d['verificationSubmitted'] ?? false,
      credits: (d['credits'] ?? 0) as int,
      lastDonationDate: (d['lastDonationDate'] as Timestamp?)?.toDate(),
      fcmToken: d['fcmToken'],
      location: d['location'] as GeoPoint?,
      alertChannels: (d['alertChannels'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v == true)) ??
          const {},
    );
  }

  /// Only the fields a client is allowed to write (rules block credits/badge).
  Map<String, dynamic> toProfileMap() => {
        'name': name,
        'phone': phone,
        'bloodGroup': bloodGroup,
        'area': area,
        'isAvailable': isAvailable,
        if (lastDonationDate != null)
          'lastDonationDate': Timestamp.fromDate(lastDonationDate!),
        if (fcmToken != null) 'fcmToken': fcmToken,
        // Coordinates only — never 'geohash', which the server derives.
        if (location != null) 'location': location,
        if (alertChannels.isNotEmpty) 'alertChannels': alertChannels,
      };
}
