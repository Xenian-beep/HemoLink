import 'package:cloud_firestore/cloud_firestore.dart';

/// A hospital in the directory (stored at hospitals/{id}, also bundled as an
/// offline asset in assets/hospitals.json so the list works before Firebase).
class Hospital {
  final String id;
  final String name;
  final String district;
  final String division;
  final String type; // 'public' | 'private'
  final String area; // locality within the district, e.g. Mirpur, Dhanmondi
  final double? lat;
  final double? lng;
  final String contact;
  final bool hasBloodBank;

  const Hospital({
    required this.id,
    required this.name,
    required this.district,
    required this.division,
    required this.type,
    this.area = '',
    this.lat,
    this.lng,
    this.contact = '',
    this.hasBloodBank = false,
  });

  factory Hospital.fromJson(Map<String, dynamic> j) => Hospital(
        id: (j['id'] ?? '').toString(),
        name: j['name'] ?? '',
        district: j['district'] ?? '',
        division: j['division'] ?? '',
        type: j['type'] ?? 'public',
        area: j['area'] ?? '',
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        contact: j['contact'] ?? '',
        hasBloodBank: j['hasBloodBank'] ?? false,
      );

  factory Hospital.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Hospital.fromJson({...d, 'id': doc.id});
  }

  /// A maps query link that opens the external maps app (no API key needed).
  Uri get mapsUri => (lat != null && lng != null)
      ? Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng')
      : Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent("$name $district Bangladesh")}');
}
