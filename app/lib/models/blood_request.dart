import 'package:cloud_firestore/cloud_firestore.dart';

enum RequestUrgency { normal, urgent, emergency }

enum RequestStatus { open, matched, fulfilled, cancelled }

/// A blood request stored at requests/{id}. Creating it triggers the
/// matchDonorsOnRequest Cloud Function (see functions/index.js).
class BloodRequest {
  final String id;
  final String requesterId;
  final String requesterName;
  final String bloodGroup; // the RECIPIENT/patient group needed
  final String hospitalName;
  final String address; // hospital address / ward — helps donors find the patient
  final String area;
  final String patientCondition;
  final int unitsNeeded;
  final RequestUrgency urgency;
  final RequestStatus status;
  final DateTime? createdAt;

  /// Optional coordinates of the hospital/patient, used to alert donors by
  /// real distance. Null falls back to district matching — never a blocker.
  final GeoPoint? location;

  const BloodRequest({
    required this.id,
    required this.requesterId,
    required this.requesterName,
    required this.bloodGroup,
    required this.hospitalName,
    this.address = '',
    required this.area,
    required this.patientCondition,
    this.unitsNeeded = 1,
    this.urgency = RequestUrgency.urgent,
    this.status = RequestStatus.open,
    this.createdAt,
    this.location,
  });

  factory BloodRequest.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return BloodRequest(
      id: doc.id,
      requesterId: d['requesterId'] ?? '',
      requesterName: d['requesterName'] ?? '',
      bloodGroup: d['bloodGroup'] ?? '',
      hospitalName: d['hospitalName'] ?? '',
      address: d['address'] ?? '',
      area: d['area'] ?? '',
      patientCondition: d['patientCondition'] ?? '',
      unitsNeeded: (d['unitsNeeded'] ?? 1) as int,
      urgency: RequestUrgency.values.firstWhere(
        (e) => e.name == d['urgency'],
        orElse: () => RequestUrgency.urgent,
      ),
      status: RequestStatus.values.firstWhere(
        (e) => e.name == d['status'],
        orElse: () => RequestStatus.open,
      ),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      location: d['location'] as GeoPoint?,
    );
  }

  Map<String, dynamic> toMap() => {
        'requesterId': requesterId,
        'requesterName': requesterName,
        'bloodGroup': bloodGroup,
        'hospitalName': hospitalName,
        'address': address,
        'area': area,
        'patientCondition': patientCondition,
        'unitsNeeded': unitsNeeded,
        'urgency': urgency.name,
        'status': status.name,
        'createdAt': FieldValue.serverTimestamp(),
        // Optional — firestore.rules keeps it out of the required-field check.
        if (location != null) 'location': location,
      };
}
