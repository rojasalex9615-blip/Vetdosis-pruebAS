import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/widgets/horizontal_choice_strip.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../domain/pending_entry.dart';

/// A disposable projection. Source failures never mean "nothing pending".
class PendingCenterScreen extends StatefulWidget {
  const PendingCenterScreen({
    super.key,
    required this.sources,
    required this.isCurrent,
    required this.sessionChanges,
    required this.onOpen,
    required this.verifyAccess,
    required this.clinicName,
    this.unavailableSources = const [],
  });
  final List<PendingSource> sources;
  final bool Function() isCurrent;
  final Listenable sessionChanges;
  final Future<Duration> Function() verifyAccess;
  final ValueChanged<PendingEntry> onOpen;
  final String clinicName;
  final List<String> unavailableSources;
  @override
  State<PendingCenterScreen> createState() => _PendingCenterScreenState();
}

class _PendingCenterScreenState extends State<PendingCenterScreen>
    with WidgetsBindingObserver {
  final entries = <String, List<PendingEntry>>{};
  final errors = <String>{};
  final loading = <String>{};
  int generation = 0;
  bool verified = false, suspended = false, denied = false;
  Timer? expiry;
  PendingState? stateFilter;
  String? sourceFilter;
  String query = '';

  bool get current => !suspended && widget.isCurrent();

  @override
  void initState() {
    super.initState();
    widget.sessionChanges.addListener(accessChanged);
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  void clear() {
    generation++;
    expiry?.cancel();
    verified = false;
    entries.clear();
    errors.clear();
    loading.clear();
  }

  void accessChanged() {
    if (!mounted || widget.isCurrent()) return;
    setState(() {
      clear();
      denied = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      suspended = false;
      refresh();
    } else {
      setState(() {
        suspended = true;
        clear();
      });
    }
  }

  Future<void> refresh() async {
    if (!mounted) return;
    setState(() {
      clear();
      denied = false;
    });
    final request = generation;
    try {
      if (!current) throw StateError('Access changed');
      final remaining = await widget.verifyAccess();
      if (!mounted || request != generation) return;
      if (!current || remaining <= Duration.zero) {
        throw StateError('Expired access');
      }
      expiry = Timer(remaining, () {
        if (mounted) {
          setState(() {
            clear();
            denied = true;
          });
        }
      });
      setState(() => verified = true);
      await Future.wait(widget.sources.map((source) => load(source, request)));
    } catch (_) {
      if (mounted && request == generation) {
        setState(() {
          clear();
          denied = true;
        });
      }
    }
  }

  Future<void> load(PendingSource source, int request) async {
    setState(() => loading.add(source.label));
    try {
      final rows = await source.load();
      if (!mounted || request != generation || !current || !verified) return;
      setState(() {
        entries[source.label] = rows;
        errors.remove(source.label);
      });
    } catch (_) {
      if (!mounted || request != generation || !current || !verified) return;
      setState(() => errors.add(source.label));
    } finally {
      if (mounted && request == generation) {
        setState(() => loading.remove(source.label));
      }
    }
  }

  @override
  void dispose() {
    clear();
    widget.sessionChanges.removeListener(accessChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = entries.values
        .expand((list) => list)
        .where(
          (entry) =>
              (stateFilter == null || entry.state == stateFilter) &&
              (sourceFilter == null || entry.source == sourceFilter) &&
              [
                    entry.title,
                    entry.source,
                    entry.patientId,
                    entry.caseId,
                    entry.episodeId,
                    entry.stayId,
                  ]
                  .whereType<String>()
                  .join(' ')
                  .toLowerCase()
                  .contains(query.trim().toLowerCase()),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Centro de pendientes')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!current || denied)
            const Text(
              'No se pudo verificar el acceso. Reconecta o vuelve a abrir desde tu clínica.',
            )
          else if (!verified)
            const Text('Verificando acceso local…')
          else ...[
            Text(
              widget.clinicName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Vista de las fuentes disponibles. Los borradores locales pertenecen a este dispositivo; no equivalen a registros confirmados. Otros borradores se consultan en su apartado de origen.',
            ),
            const SizedBox(height: 12),
            for (final source in widget.unavailableSources)
              Text(
                'No se consulta en esta sesión: $source. Puede haber borradores en su apartado de origen.',
              ),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar pendiente',
                hintText: 'Paciente, caso o apartado',
                prefixIcon: Icon(VetIcons.search),
              ),
              onChanged: (value) => setState(() => query = value),
            ),
            const SizedBox(height: 12),
            HorizontalChoiceStrip(
              children: [
                ChoiceChip(
                  label: const Text('Todos los estados'),
                  selected: stateFilter == null,
                  onSelected: (_) => setState(() => stateFilter = null),
                ),
                for (final value in PendingState.values)
                  ChoiceChip(
                    label: Text(value.label),
                    selected: stateFilter == value,
                    onSelected: (_) => setState(() => stateFilter = value),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            HorizontalChoiceStrip(
              children: [
                ChoiceChip(
                  label: const Text('Todos los apartados'),
                  selected: sourceFilter == null,
                  onSelected: (_) => setState(() => sourceFilter = null),
                ),
                for (final source in widget.sources)
                  ChoiceChip(
                    label: Text(source.label),
                    selected: sourceFilter == source.label,
                    onSelected: (_) =>
                        setState(() => sourceFilter = source.label),
                  ),
              ],
            ),
            for (final source in loading) Text('Consultando: $source…'),
            for (final source in errors)
              Text(
                'No se pudo consultar: $source. Puede haber pendientes sin mostrar.',
              ),
            if (loading.isEmpty && rows.isEmpty)
              Text(
                errors.isEmpty
                    ? 'No hay pendientes en las fuentes y filtros consultados.'
                    : 'No hay resultados disponibles en este filtro. La consulta está incompleta.',
              ),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: VetCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('${row.source} · ${row.state.label}'),
                      Text(row.detail),
                      if (row.patientId != null)
                        Text('Paciente: ${row.patientId}'),
                      if (row.caseId != null) Text('Caso: ${row.caseId}'),
                      if (row.episodeId != null)
                        Text('Episodio: ${row.episodeId}'),
                      if (row.stayId != null) Text('Estancia: ${row.stayId}'),
                      if (row.route != null)
                        TextButton.icon(
                          icon: const Icon(VetIcons.chevronRight),
                          label: const Text('Abrir apartado'),
                          onPressed: () {
                            if (!current || !verified) return;
                            widget.onOpen(row);
                          },
                        ),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: current ? refresh : null,
            icon: const Icon(VetIcons.refresh),
            label: const Text('Actualizar pendientes'),
          ),
        ],
      ),
    );
  }
}
