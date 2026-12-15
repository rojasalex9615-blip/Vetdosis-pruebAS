import 'package:flutter/material.dart';
import '../domain/local_action.dart';

class LocalTools {
  const LocalTools(this.targets, this.open);
  final Set<LocalTarget> targets;
  final Future<void> Function(BuildContext, LocalAction) open;
}

/// Available even before creating a conversation or selecting a provider.
class LocalToolMenu extends StatefulWidget {
  const LocalToolMenu({super.key, required this.tools});
  final LocalTools tools;
  @override
  State<LocalToolMenu> createState() => _LocalToolMenuState();
}

class _LocalToolMenuState extends State<LocalToolMenu> {
  final input = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> open(LocalTarget target) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final query = input.text.trim();
      final action = target == LocalTarget.agenda
          ? LocalAction.parse('agenda: $query')!
          : target == LocalTarget.book
          ? LocalAction.parse(
              'Agenda una cita ${query.isEmpty ? "" : "para $query"}',
            )!
          : LocalAction(target, query: query);
      await widget.tools.open(context, action);
      if (mounted) input.clear();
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

  @override
  Widget build(BuildContext context) {
    final targets = widget.tools.targets;
    if (targets.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.bolt_outlined),
      title: const Text('Acciones locales'),
      subtitle: const Text('Sin enviar datos a la IA'),
      children: [
        if (targets.any((t) => t != LocalTarget.calculations))
          TextField(
            controller: input,
            enabled: !busy,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Búsqueda opcional',
              hintText: 'Nombre, medicamento, hoy o mañana',
              border: OutlineInputBorder(),
            ),
          ),
        if (targets.contains(LocalTarget.book))
          const Text(
            'Para una cita, escribe «Luna mañana a las 10 con recordatorio».',
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final target in targets)
              ActionChip(
                label: Text(target.label),
                onPressed: busy ? null : () => open(target),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
