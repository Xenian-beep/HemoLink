import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../models/hospital.dart';

/// Loads the hospital directory. Prefers live Firestore data; falls back to the
/// bundled assets/hospitals.json so the list works offline / before Firebase.
class HospitalService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<List<Hospital>> loadHospitals() async {
    // Try Firestore first.
    try {
      final snap = await _db.collection('hospitals').get();
      if (snap.docs.isNotEmpty) {
        return snap.docs.map(Hospital.fromDoc).toList();
      }
    } catch (_) {
      // Firebase not configured yet, or offline — fall through to bundled data.
    }
    return _loadFromAsset();
  }

  Future<List<Hospital>> _loadFromAsset() async {
    final raw = await rootBundle.loadString('assets/hospitals.json');
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Hospital.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
