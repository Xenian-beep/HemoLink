import 'package:url_launcher/url_launcher.dart';

/// Launches phone calls and WhatsApp chats to a donor/requester.
/// Contact info is only shown/used AFTER a donor accepts a request — never in
/// public lists (privacy guardrail).
class ContactLauncher {
  /// Opens the phone dialer with the number pre-filled (user still presses call).
  static Future<void> call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  /// Opens WhatsApp chat. [phone] must be digits with country code, no '+'.
  static Future<void> whatsapp(String phone, {String? message}) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final text = message != null ? '?text=${Uri.encodeComponent(message)}' : '';
    final uri = Uri.parse('https://wa.me/$digits$text');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
