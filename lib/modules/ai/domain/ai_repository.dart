/// Chat kinds kept in `ai_chats.kind`. Only [assistant] chats belong to the
/// assistant history; [help] and [support] are separate products that must not
/// read as assistant conversations.
abstract final class AiChatKind {
  static const assistant = 'assistant';
  static const help = 'help';
  static const support = 'support';
}

abstract interface class AiRepository {
  Future<Map<String, dynamic>> dashboard(String clinic);
  Future<String> create(
    String clinic,
    String title,
    String operation, {
    String kind = AiChatKind.assistant,
  });
  Future<List<Map<String, dynamic>>> messages(String chat);
  Future<void> policy(
    String chat,
    int version,
    String visibility,
    String context,
    List<String> audience,
  );
  Future<void> abandon(String chat);
  Future<void> delete(String chat);
  Future<void> saveKey(
    String provider,
    String scope,
    String clinic,
    String key,
  );
  Future<void> rotateKey(String connection, String key);
  Future<void> disableKey(String connection);
  Future<List<Map<String, dynamic>>> models(String connection);
  Future<void> send(
    String chat,
    String connection,
    String model,
    String message,
    String operation,
    bool personal,
    bool team,
  );
}

/// Server-side operational cycle for the payment reference. `prepare` sends
/// with `operational: true` and returns the typed draft plus the confirmation
/// bound to actor, clinic, operation, payload and expiry; `commit` re-authorizes
/// and writes `pay_report` once per operation. Neither path captures a charge.
abstract interface class OperationalAiGateway {
  Future<Map<String, dynamic>> prepareOperationalPayment({
    required String chat,
    required String connection,
    required String model,
    required String message,
    required String operation,
    required bool personal,
    required bool team,
  });

  Future<Map<String, dynamic>> commitOperationalPayment({
    required String clinic,
    required String operation,
    required Map<String, dynamic> confirmation,
    required Map<String, dynamic> payload,
    required bool confirmed,
  });
}

abstract interface class StarterAiRepository {
  Future<Map<String, dynamic>> starterStatus(String clinic);
  Future<String> starterHelp(String clinic, String topic, String operation);
  Future<String> starterChat(
    String clinic,
    String? chat,
    String message,
    String operation,
  );
}
