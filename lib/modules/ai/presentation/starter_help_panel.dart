import '../domain/local_action.dart';
import 'local_tools.dart';
import '../../patients/domain/patient_draft.dart';
import 'patient_intake.dart';
import 'ai_labels.dart';

import 'package:flutter/material.dart';

import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import '../../../vet_ui/vet_components.dart';
import '../../../core/widgets/accent_glow.dart';
import '../domain/ai_repository.dart';

const starterTopics = <String, String>{
  'getting_started': 'Primeros pasos',
  'permissions': 'Roles y permisos',
  'payments': 'Planes, ventas y caja',
  'notifications': 'Avisos y notificaciones',
  'report_problem': 'Reportar un problema',
  'privacy': 'Privacidad y contexto',
};

const _serviceUnavailable =
    'El servicio de ayuda incluida no responde en este momento. Intenta de nuevo más tarde o abre soporte humano.';

const _topicPrompts = <String, String>{
  'getting_started': '¿Cómo empiezo a usar mi espacio personal o mi clínica?',
  'permissions': '¿Cómo funcionan los roles, las invitaciones y los permisos?',
  'payments':
      '¿Cómo distingo mi suscripción de los cobros a clientes y cierro caja?',
  'notifications':
      '¿Cómo activo los avisos de hospitalización y qué límites tienen?',
  'report_problem': '¿Cómo reporto un problema y contacto a soporte humano?',
  'privacy': '¿Cómo elijo la privacidad y el contexto de mis chats?',
};

/// La ayuda de la app, que por dentro usa IA.
///
/// Vive en «Ayuda y soporte», no en el Asistente. Responde dudas de USO DE LA
/// APP a partir de la guía pública y conserva la conversación en un chat
/// `kind='help'`, separado del historial del Asistente.
///
/// No envía expedientes, adjuntos ni claves: solo el texto que el usuario
/// escribe en esta caja y la guía pública. El servidor mantiene la cuota y el
/// aviso de que no es asesoría clínica.
class StarterHelpPanel extends StatefulWidget {
  const StarterHelpPanel({
    super.key,
    required this.repository,
    required this.chats,
    required this.clinic,
    this.onHumanSupport,
    this.patientIntake,
    this.localTools,
  });
  final StarterAiRepository repository;
  final PatientIntake? patientIntake;
  final LocalTools? localTools;

  /// Solo para leer la respuesta recién creada con [AiRepository.messages].
  final AiRepository chats;
  final String clinic;
  final VoidCallback? onHumanSupport;
  @override
  State<StarterHelpPanel> createState() => _StarterHelpPanelState();
}

class _StarterHelpPanelState extends State<StarterHelpPanel> {
  Map<String, dynamic>? data;
  final composer = TextEditingController();
  String? chat;
  List<Map<String, dynamic>> messages = [];
  bool consent = false, busy = false, resolved = false;
  String? error;
  String operation = newOperationId();
  bool get exhausted {
    final used = data?['used'], limit = data?['limit'];
    return used is num && limit is num && used >= limit;
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    composer.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final d = await widget.repository.starterStatus(widget.clinic);
      if (mounted) {
        setState(() {
          data = d;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          data = null;
          error = e is FormatException ? e.message : _serviceUnavailable;
        });
      }
    }
  }

  LocalAction? get localAction => LocalAction.parse(composer.text);

  Future<void> openLocal() async {
    final action = localAction;
    final tools = widget.localTools;
    if (action == null ||
        tools == null ||
        !tools.targets.contains(action.target)) {
      return;
    }
    setState(() {
      busy = true;
      consent = false;
    });
    try {
      await tools.open(context, action);
      if (mounted) {
        composer.clear();
        operation = newOperationId();
      }
    } on FormatException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool get localIntake => PatientDraft.isCommand(composer.text);

  Future<void> reviewIntake() async {
    final intake = widget.patientIntake;
    if (busy || intake == null || !localIntake) return;
    setState(() {
      busy = true;
      consent = false;
      error = null;
    });
    try {
      if (await intake.review(context, composer.text) && mounted) {
        composer.clear();
      }
    } on FormatException catch (e) {
      if (mounted) error = e.message;
    } catch (_) {
      if (mounted) {
        error = 'No se pudo abrir el alta. Revisa tu conexión y permisos.';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final text = composer.text.trim();
    if (busy ||
        localAction != null ||
        localIntake ||
        !consent ||
        text.isEmpty) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = await widget.repository.starterChat(
        widget.clinic,
        chat,
        text,
        operation,
      );
      final rows = await widget.chats.messages(id);
      if (!mounted) return;
      setState(() {
        chat = id;
        messages = rows;
        composer.clear();
        operation = newOperationId();
      });
      await load();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is FormatException ? e.message : _serviceUnavailable;
          // Keep the existing key if the server might still finish the request.
          if (e is StarterAiFailure && e.confirmedFailed) {
            operation = newOperationId();
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void reset() => setState(() {
    chat = null;
    messages = [];
    operation = newOperationId();
  });

  Widget _topicChip(BuildContext context, String key, String label) {
    final colors = Theme.of(context).colorScheme;
    final active = composer.text == _topicPrompts[key];
    final highContrast = MediaQuery.highContrastOf(context);
    return Semantics(
      selected: active,
      child: AccentGlow(
        color: colors.primary,
        radius: 16,
        emphasis: .85,
        enabled: active && !busy && !highContrast,
        child: ActionChip(
          key: ValueKey('starter-topic-$key'),
          label: Text(label),
          backgroundColor: highContrast ? null : active
              ? colors.primary.withValues(alpha: .22)
              : colors.surface.withValues(alpha: .58),
          side: active ? BorderSide(color: colors.primary) : null,
          onPressed: busy ? null : () => setState(() {
            composer.text = _topicPrompts[key]!;
            operation = newOperationId();
          }),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = data?['enabled'] == true;
    return VetCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ayuda IA incluida',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text(
              'Sin API key propia. Responde dudas de uso de la app con la guía pública. No escribas datos de pacientes, expedientes, adjuntos ni claves. No ofrece asesoría clínica.',
            ),
            if (widget.patientIntake case final intake?)
              PatientActions(
                key: ValueKey((
                  intake.member.userId,
                  intake.member.clinicId,
                  intake.member.role,
                )),
                intake: intake,
              ),
            if (widget.localTools case final tools?)
              LocalToolMenu(key: ValueKey(widget.clinic), tools: tools),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Text(error!)
            else if (data == null || !ready)
              const Text(
                'La ayuda incluida aún no está activada. Puedes continuar con la guía o consultar soporte.',
              ),
            if (data != null)
              Text(
                'Proveedor: ${aiProviderLabels[data!['provider']] ?? data!['provider']} · modelo: ${data!['model']} · intentos hoy (UTC): ${data!['used']} / ${data!['limit']}',
              ),
            if (exhausted && !resolved) ...[
              const SizedBox(height: 12),
              Card(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '¿Se resolvió tu duda?',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Ya usaste los ${data!['limit']} intentos de ayuda incluida de hoy. Si no se resolvió, abre un reporte para soporte humano.',
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: () => setState(() => resolved = true),
                            child: const Text('Sí'),
                          ),
                          OutlinedButton(
                            onPressed: widget.onHumanSupport,
                            child: const Text('No, abrir soporte'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (messages.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final message in messages)
                _HelpBubble(
                  message: message,
                  onHumanSupport: widget.onHumanSupport,
                ),
            ],
            const SizedBox(height: 12),
            Text('Temas de ayuda · desliza para ver más',
                style: Theme.of(context).textTheme.bodySmall),
            SingleChildScrollView(
              key: const ValueKey('starter-topic-strip'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  for (final entry in starterTopics.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _topicChip(context, entry.key, entry.value),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: composer,
              maxLength: 1000,
              maxLines: 3,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Pregunta sobre el uso de la app',
              ),
              onChanged: (_) => setState(() {
                if (localIntake || localAction != null) consent = false;
                operation = newOperationId();
              }),
            ),
            if (localAction case final action?) ...[
              if (widget.localTools?.targets.contains(action.target) ==
                  true) ...[
                const Text('Acción local · No se envía a la IA.'),
                FilledButton(
                  onPressed: busy ? null : openLocal,
                  child: Text(action.target.label),
                ),
              ] else
                const Text('Acción no disponible con tu acceso actual.'),
            ] else if (localIntake) ...[
              if (widget.patientIntake?.available == true) ...[
                const Text('Alta local · No se envía al proveedor de IA.'),
                FilledButton(
                  onPressed: busy ? null : reviewIntake,
                  child: const Text('Revisar alta'),
                ),
              ] else
                const Text('El alta requiere acceso a Pacientes.'),
            ] else ...[
              CheckboxListTile(
                value: consent,
                onChanged: busy
                    ? null
                    : (v) => setState(() => consent = v ?? false),
                title: const Text(
                  'Autorizo enviar mis preguntas de uso de la app y la guía pública al proveedor incluido. No escribiré datos de pacientes, expedientes, adjuntos ni claves.',
                ),
              ),
              FilledButton(
                onPressed:
                    busy || !consent || !ready || composer.text.trim().isEmpty
                    ? null
                    : send,
                child: const Text('Enviar'),
              ),
            ],
            if (chat != null)
              TextButton(
                onPressed: busy ? null : reset,
                child: const Text('Nueva conversación'),
              ),
            if (widget.onHumanSupport != null)
              OutlinedButton.icon(
                onPressed: busy ? null : widget.onHumanSupport,
                icon: const Icon(Icons.support_agent),
                label: const Text('Soporte humano'),
              ),
            TextButton(
              onPressed: busy ? null : load,
              child: const Text('Actualizar disponibilidad'),
            ),
            const Text(
              'Respuesta orientativa, guardada en un chat privado de ayuda. Sujeta a disponibilidad y límites del proveedor. No cambia automáticamente a modelos de pago.',
            ),
          ],
        ),
      ),
    );
  }
}

class _HelpBubble extends StatelessWidget {
  const _HelpBubble({required this.message, this.onHumanSupport});
  final Map<String, dynamic> message;
  final VoidCallback? onHumanSupport;
  static final _supportLink = RegExp(
    r'\[Soporte humano\]\((?:#soporte-humano|soporte://humano)\)',
  );
  @override
  Widget build(BuildContext context) {
    final user = message['role'] == 'user';
    final colors = Theme.of(context).colorScheme;
    final body = message['body'] as String? ?? '';
    final parts = user ? [body] : body.split(_supportLink);
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: user ? colors.primaryContainer : colors.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: parts.length == 1
            ? SelectableText(body)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < parts.length; i++) ...[
                    if (parts[i].isNotEmpty) SelectableText(parts[i]),
                    if (i < parts.length - 1)
                      TextButton.icon(
                        onPressed: onHumanSupport,
                        icon: const Icon(Icons.support_agent, size: 18),
                        label: const Text('Abrir soporte humano'),
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}
