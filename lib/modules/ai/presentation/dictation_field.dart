import 'package:flutter/material.dart';
import '../../patients/application/voice_dictation.dart';
import '../../../vet_ui/vet_icons.dart';

class DictationField extends StatefulWidget {
  const DictationField({
    super.key,
    required this.controller,
    required this.label,
    this.voice,
    this.onChanged,
    this.onListening,
    this.maxLength = 4000,
  });
  final TextEditingController controller;
  final String label;
  final VoiceDictation? voice;
  final VoidCallback? onChanged;
  final ValueChanged<bool>? onListening;
  final int maxLength;
  @override
  State<DictationField> createState() => _DictationFieldState();
}

class _DictationFieldState extends State<DictationField>
    with WidgetsBindingObserver {
  late final VoiceDictation voice = widget.voice ?? DeviceVoiceDictation();
  bool listening = false, stopping = false, consenting = false;
  bool stopUnconfirmed = false;
  int generation = 0;
  String? error;
  String pending = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    voice.stop().catchError((Object _) {});
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if (consenting) generation++;
      if (listening || stopUnconfirmed) stop();
    }
  }

  Future<void> stop() async {
    if (stopping || (!listening && !stopUnconfirmed)) return;
    final request = ++generation;
    setState(() {
      listening = false;
      stopping = true;
      stopUnconfirmed = true;
    });
    try {
      await voice.stop();
      if (mounted && request == generation) {
        setState(() {
          stopping = false;
          stopUnconfirmed = false;
          if (error == 'No se pudo confirmar la detención del micrófono.') {
            error = null;
          }
        });
        widget.onListening?.call(false);
      }
    } catch (_) {
      if (mounted && request == generation) {
        setState(() {
          stopping = false;
          error = 'No se pudo confirmar la detención del micrófono.';
        });
        // Keep the parent blocked until a subsequent stop succeeds.
      }
    }
  }

  Future<void> toggle() async {
    if (stopping || consenting) return;
    if (listening || stopUnconfirmed) {
      await stop();
      return;
    }
    final request = ++generation;
    setState(() => consenting = true);
    final allowed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Autorizar dictado'),
        content: const Text(
          'El reconocimiento de voz del dispositivo puede usar servicios externos. '
          'No dictes información identificable sin autorización. '
          'La transcripción quedará separada hasta que decidas incorporarla.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Autorizar micrófono'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => consenting = false);
    if (allowed != true || request != generation) return;
    setState(() {
      listening = true;
      error = null;
      pending = '';
    });
    widget.onListening?.call(true);
    try {
      final ready = await voice.start(
        (text) {
          if (!mounted || request != generation || !listening) return;
          if (text.length > widget.maxLength) {
            setState(() => error =
                'La transcripción supera el límite del campo. Detén el dictado y revisa el texto.');
            return;
          }
          setState(() => pending = text);
        },
        (message) {
          if (mounted && request == generation && listening) {
            setState(() => error = message);
            stop();
          }
        },
      );
      if (!mounted || request != generation) return;
      if (!ready) {
        setState(() => error =
            'El dictado no está disponible. Puedes escribir el texto.');
        await stop();
      }
    } catch (_) {
      if (mounted && request == generation) {
        setState(() => error =
            'No se pudo iniciar el micrófono. Puedes escribir el texto.');
        await stop();
      }
    }
  }

  void incorporate() {
    if (listening || stopping || stopUnconfirmed || pending.trim().isEmpty) return;
    final value = [widget.controller.text.trimRight(), pending.trim()]
        .where((e) => e.isNotEmpty).join('\n');
    if (value.length > widget.maxLength) {
      setState(() => error = 'El texto combinado supera el límite del campo.');
      return;
    }
    widget.controller.text = value;
    setState(() {
      pending = '';
      error = null;
    });
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: widget.controller,
        maxLines: 6,
        maxLength: widget.maxLength,
        onChanged: (_) => widget.onChanged?.call(),
        decoration: InputDecoration(labelText: widget.label),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: stopping || consenting ||
                  (!listening && !stopUnconfirmed && pending.isNotEmpty)
              ? null : toggle,
          icon: Icon(listening || stopUnconfirmed ? VetIcons.stop : VetIcons.mic),
          label: Text(stopUnconfirmed
              ? 'Reintentar detención'
              : listening ? 'Detener dictado' : 'Dictar texto'),
        ),
      ),
      if (pending.isNotEmpty) ...[
        const Text('Transcripción provisional · no incorporada'),
        SelectableText(pending),
        Wrap(spacing: 8, children: [
          TextButton(
            onPressed: listening || stopping || stopUnconfirmed ? null : () => setState(() => pending = ''),
            child: const Text('Descartar transcripción'),
          ),
          FilledButton(
            onPressed: listening || stopping || stopUnconfirmed ? null : incorporate,
            child: const Text('Incorporar transcripción'),
          ),
        ]),
      ],
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      const Text(
        'Revisa la transcripción antes de usarla. La disponibilidad del dictado depende del teléfono.',
      ),
    ],
  );
}

class VoiceNoteScreen extends StatefulWidget {
  const VoiceNoteScreen({
    super.key,
    required this.label,
    required this.initial,
    this.voice,
  });
  final String label, initial;
  final VoiceDictation? voice;
  @override
  State<VoiceNoteScreen> createState() => _VoiceNoteScreenState();
}

class _VoiceNoteScreenState extends State<VoiceNoteScreen> {
  late final controller = TextEditingController(text: widget.initial);
  bool listening = false, reviewed = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.label)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DictationField(
          controller: controller,
          label: 'Nota escrita o dictada',
          voice: widget.voice,
          onChanged: () => setState(() => reviewed = false),
          onListening: (v) => setState(() => listening = v),
        ),
        CheckboxListTile(
          title: const Text('Revisé y corregí la transcripción'),
          value: reviewed,
          onChanged: listening
              ? null
              : (v) => setState(() => reviewed = v == true),
        ),
        FilledButton(
          onPressed: listening || !reviewed
              ? null
              : () => Navigator.pop(context, controller.text.trim()),
          child: const Text('Incorporar texto revisado'),
        ),
      ],
    ),
  );
}
