import 'package:cloud_functions/cloud_functions.dart';

/// Calls the server-side Cloud Functions (matching lives in a Firestore trigger;
/// these are the callable ones the app invokes directly).
class FunctionsService {
  final FirebaseFunctions _fns = FirebaseFunctions.instance;

  /// Verify a bKash/Nagad transaction for a voluntary PLATFORM-FUND
  /// contribution (never tied to a request or donor). The SERVER confirms the
  /// payment with the provider — the client only passes the transaction id.
  Future<bool> verifyPayment({
    required String provider, // 'bkash' | 'nagad'
    required String trxId,
    required int expectedAmount,
  }) async {
    final res = await _fns.httpsCallable('verifyPayment').call({
      'provider': provider,
      'trxId': trxId,
      'expectedAmount': expectedAmount,
    });
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['verified'] ?? false) as bool;
  }

  /// Free emergency re-alert (repeat push + SMS when configured) to matched
  /// donors for a request the caller owns. Server-side rate-limited.
  /// Returns how many donors were reached.
  Future<int> sendEmergencyBlast(String requestId) async {
    final res = await _fns.httpsCallable('sendEmergencyBlast').call({
      'requestId': requestId,
    });
    final data = Map<String, dynamic>.from(res.data as Map);
    return (data['sent'] ?? 0) as int;
  }

  /// RAG assistant (FR-7): ask a blood-donation question. The server retrieves
  /// knowledge-base chunks from the Firestore vector index and answers with an
  /// LLM. Returns the answer text plus the titles of the sources used.
  Future<({String answer, List<String> sources})> askAssistant(
      String question) async {
    final res = await _fns
        .httpsCallable('askAssistant',
            options: HttpsCallableOptions(
                timeout: const Duration(seconds: 60)))
        .call({'question': question});
    final data = Map<String, dynamic>.from(res.data as Map);
    return (
      answer: (data['answer'] ?? '') as String,
      sources: List<String>.from(data['sources'] ?? const []),
    );
  }
}
