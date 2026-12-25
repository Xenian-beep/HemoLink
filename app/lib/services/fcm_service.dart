import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'firestore_service.dart';

/// Handles push-notification permission, token storage, and foreground messages.
class FcmService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FirestoreService _firestore;

  FcmService(this._firestore);

  /// Call once after login: request permission, save the token, keep it fresh.
  /// No-op on web: push there needs a service worker + VAPID key, and donors
  /// are alerted through the mobile app.
  Future<void> init(String uid) async {
    if (kIsWeb) return;

    await _fcm.requestPermission(alert: true, badge: true, sound: true);

    final token = await _fcm.getToken();
    if (token != null) {
      await _firestore.updateFcmToken(uid, token);
    }

    // Token can rotate; persist new ones so alerts keep arriving.
    _fcm.onTokenRefresh.listen((t) => _firestore.updateFcmToken(uid, t));
  }

  /// Foreground messages (app open). Wire this to an in-app banner/snackbar.
  Stream<RemoteMessage> get onForegroundMessage =>
      FirebaseMessaging.onMessage;

  /// Taps that opened the app from a notification.
  Stream<RemoteMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp;
}
