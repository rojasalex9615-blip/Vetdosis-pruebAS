import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/ai_repository.dart';

class SupabaseAiRepository implements AiRepository, StarterAiRepository, AiActionRepository {
  SupabaseAiRepository(this.client);
  final SupabaseClient client;
  Future<dynamic> gateway(Map<String, dynamic> body) async {
    final r = await client.functions.invoke('ai-gateway', body: body);
    if (r.status != 200 || r.data is! Map || r.data['error'] != null) {
      throw const FormatException(
        'IA no disponible. Revisa configuración, permisos o límite de uso.',
      );
    }
    return r.data;
  }

  Future<Map<String, dynamic>> starterCall(Map<String, dynamic> body) async {
    try {
      final response = await client.functions.invoke('starter-ai', body: body);
      final data = _starterResponseMap(response.data);
      if (response.status != 200 || data == null || data['error'] != null) {
        throw _starterFailure(response.status, data);
      }
      return data;
    } on FunctionException catch (error) {
      throw _starterFailure(error.status, _starterResponseMap(error.details));
    } on StarterAiFailure {
      rethrow;
    } on Exception {
      throw _starterFailure(null, null);
    }
  }

  static Map<String, dynamic>? _starterResponseMap(Object? raw) {
    Object? data = raw;
    if (raw is String) {
      try {
        data = jsonDecode(raw);
      } on FormatException {
        return null;
      }
    }
    return data is Map<String, dynamic> ? data : null;
  }

  static StarterAiFailure _starterFailure(
    int? status,
    Map<String, dynamic>? data,
  ) {
    final code = data?['error'];
    final message = switch (code) {
      'starter_ai_daily_limit' => 'Se agotó tu cuota diaria de ayuda incluida. Puedes continuar con soporte humano.',
      'beta_write_denied' ||
      'access_denied' ||
      'help_request_denied' ||
      'authentication_required' => 'No tienes permiso o sesión vigente para usar la ayuda incluida en esta clínica.',
      'starter_ai_not_configured' => 'La ayuda incluida aún no está configurada en el servidor. Puedes continuar con la guía o abrir soporte humano.',
      'invalid_help_message' ||
      'fixed_help_topics_only' ||
      'request_too_large' => 'La consulta no cumple el formato permitido. Revisa el texto e intenta de nuevo.',
      'request_started_or_failed' ||
      'request_already_claimed_or_denied' ||
      'access_changed' => 'La consulta no se pudo confirmar. Actualiza la disponibilidad antes de reintentar.',
      _ when status == 401 || status == 403 => 'No tienes permiso o sesión vigente para usar la ayuda incluida en esta clínica.',
      _ => 'El servicio de ayuda incluida no responde en este momento. Intenta de nuevo más tarde o abre soporte humano.',
    };
    return StarterAiFailure(
      message,
      confirmedFailed:
          status == 503 &&
          code == 'starter_ai_unavailable' &&
          data?['request_failed'] == true,
    );
  }

  @override
  Future<Map<String, dynamic>> starterStatus(String clinic) =>
      starterCall({'action': 'status', 'clinic': clinic});
  @override
  Future<String> starterHelp(
    String clinic,
    String topic,
    String operation,
  ) async =>
      (await starterCall({
            'action': 'send',
            'clinic': clinic,
            'topic': topic,
            'operation': operation,
            'consent': true,
          }))['chat']
          as String;
  @override
  Future<String> starterChat(
    String clinic,
    String? chat,
    String message,
    String operation,
  ) async =>
      (await starterCall({
            'action': 'send',
            'clinic': clinic,
            'chat': chat,
            'message': message,
            'operation': operation,
            'consent': true,
          }))['chat']
          as String;
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async =>
      Map<String, dynamic>.from(
        await client.rpc('ai_dashboard', params: {'p_clinic': clinic}) as Map,
      );
  @override
  Future<String> create(
    String clinic,
    String title,
    String operation, {
    String kind = AiChatKind.assistant,
  }) async => await client.rpc(
    'ai_chat_create',
    params: {
      'p_clinic': clinic,
      'p_title': title,
      'p_operation': operation,
      'p_kind': kind,
    },
  ) as String;
  @override
  Future<List<Map<String, dynamic>>> messages(String chat) async =>
      (await client.rpc('ai_messages_read', params: {'p_chat': chat}) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  @override
  Future<void> policy(
    String chat,
    int version,
    String visibility,
    String context,
    List<String> audience,
  ) async {
    await client.rpc(
      'ai_chat_policy',
      params: {
        'p_id': chat,
        'p_version': version,
        'p_visibility': visibility,
        'p_context': context,
        'p_audience': audience,
      },
    );
  }

  @override
  Future<void> abandon(String chat) async {
    await client.rpc('ai_request_abandon', params: {'p_chat': chat});
  }

  @override
  Future<void> delete(String chat) async {
    await client.rpc('ai_chat_delete', params: {'p_chat': chat});
  }

  @override
  Future<void> saveKey(
    String provider,
    String scope,
    String clinic,
    String key,
  ) async {
    await gateway({
      'action': 'save_key',
      'provider': provider,
      'scope': scope,
      'clinic': clinic,
      'key': key,
    });
  }

  @override
  Future<void> rotateKey(String connection, String key) async {
    await gateway({
      'action': 'rotate_key',
      'connection': connection,
      'key': key,
    });
  }

  @override
  Future<void> disableKey(String connection) async {
    await client.rpc('ai_connection_disable', params: {'p_id': connection});
  }

  @override
  Future<List<Map<String, dynamic>>> models(String connection) async =>
      ((await gateway({'action': 'models', 'connection': connection}))['models']
              as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  @override
  Future<void> send(
    String chat,
    String connection,
    String model,
    String message,
    String operation,
    bool personal,
    bool team,
  ) async {
    await gateway({
      'action': 'send',
      'chat': chat,
      'connection': connection,
      'model': model,
      'message': message,
      'operation': operation,
      'personal': personal,
      'team': team,
    });
  }
  @override
  Future<String?> proposeAction(
    String chat, String connection, String model, String message,
    String operation, bool personal, bool team, String actionKind,
  ) async {
    if (!modelActionBridgeEnabled) return null;
    final intent = modelActionBridgeBetaEnabled ? betaActionIntent[actionKind] : message;
    if (intent == null || intent.isEmpty) return null;
    final endpoint = modelActionBridgeBetaEnabled
        ? 'ai-action-gateway-beta'
        : 'ai-action-gateway-qa';
    try {
      final response = await client.functions.invoke(endpoint, body: {
        'action': 'send',
        'chat': chat,
        'connection': connection,
        'model': model,
        'message': intent,
        'operation': operation,
        'personal': false,
        'team': false,
        'consent': true,
        'action_kind': actionKind,
      });
      if (response.status != 200 || response.data is! Map) return null;
      final result = response.data as Map;
      final proposed = result['proposed_action'];
      return result['state'] == 'done' && proposed is String && proposed == actionKind
          ? proposed : null;
    } on FunctionException {
      // Missing QA endpoint or an authorization/provider failure is not a
      // model proposal. The caller can still choose explicit local navigation.
      return null;
    }
  }
}
