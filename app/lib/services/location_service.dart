import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

/// Result of a location request: either coordinates, or the reason we have none.
class LocationResult {
  final GeoPoint? point;
  final String? error;

  const LocationResult.success(this.point) : error = null;
  const LocationResult.failure(this.error) : point = null;

  bool get ok => point != null;
}

/// One-shot device location capture.
///
/// Location is always OPTIONAL in HemoLink: a donor who declines it (or
/// whose device has GPS off) still matches on their district, so every failure
/// path here returns a message to show rather than throwing. The one thing we
/// must not do is silently record a stale or wrong position — a donor alerted
/// for a hospital 200 km away is worse than one matched by district.
class LocationService {
  /// Ask for permission if needed, then read the current position.
  static Future<LocationResult> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationResult.failure(
          'Location is turned off on this device. Turn it on, or pick your district instead.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      return const LocationResult.failure(
          'Location permission denied. Your district will be used instead.');
    }
    if (permission == LocationPermission.deniedForever) {
      return const LocationResult.failure(
          'Location permission is permanently denied. Enable it in Settings, '
          'or continue with your district.');
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium, // street level is plenty for matching
          timeLimit: Duration(seconds: 20),
        ),
      );
      return LocationResult.success(GeoPoint(pos.latitude, pos.longitude));
    } catch (e) {
      return const LocationResult.failure(
          'Could not get a location fix. Your district will be used instead.');
    }
  }
}
