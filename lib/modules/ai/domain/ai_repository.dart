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

/// A safe message for included help. Only a confirmed failed request may
/// receive a fresh operation key on a deliberate retry.
final class StarterAiFailure extends FormatException {
  const StarterAiFailure(super.message, {required this.confirmedFailed});

  final bool confirmedFailed;
}

/// The isolated model-action gateway is never available in a default build.
const modelActionBridgeQaEnabled = bool.fromEnvironment('VETDOSIS_AI_ACTION_BRIDGE_QA');

/// Public candidate remains off unless explicitly compiled for review.
const modelActionBridgeBetaEnabled = bool.fromEnvironment('VETDOSIS_AI_ACTION_BRIDGE_BETA');

/// Two environments cannot be enabled together; ambiguous build fails closed.
const modelActionBridgeEnabled = modelActionBridgeQaEnabled != modelActionBridgeBetaEnabled;

/// Public proposal contains no user text or clinical data, only a reviewed
/// canonical intent. Keep in parity with ai_action_beta_protocol.mjs.
const betaActionIntent = <String, String>{
  'patient_intake': 'Abrir formulario de alta de paciente.',
  'agenda': 'Abrir agenda para consulta.',
  'book': 'Abrir formulario de cita.',
  'reference': 'Abrir búsqueda por principio activo.',
  'brand': 'Abrir búsqueda por marca.',
  'calculations': 'Abrir selector de calculadoras.',
};

/// Optional protocol: older gateways and repository implementations remain valid.
/// The provider can propose a single reviewed navigation, never mutate records.
abstract interface class AiActionRepository {
  Future<String?> proposeAction(
    String chat, String connection, String model, String message,
    String operation, bool personal, bool team, String actionKind,
  );
}
