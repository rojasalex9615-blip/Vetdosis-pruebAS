import 'dart:async';
import 'package:flutter/material.dart';
import '../../../vet_ui/vet_format.dart';
import '../../patients/domain/patient_models.dart';
import '../data/local_dose_record_store.dart';
import '../domain/pauta_farmacologica.dart';
import 'farmacologico_dose_screen.dart';

class PatientDoseCalculationsScreen extends StatefulWidget {
  const PatientDoseCalculationsScreen({
    super.key,
    required this.patient,
    required this.clinicId,
    required this.actorId,
    required this.store,
  });
  final VetPatient patient;
  final String clinicId, actorId;
  final SharedDoseRecordStore store;
  @override
  State<PatientDoseCalculationsScreen> createState() =>
      _PatientDoseCalculationsScreenState();
}

class _PatientDoseCalculationsScreenState
    extends State<PatientDoseCalculationsScreen>
    with WidgetsBindingObserver {
  DoseWorkspace? data;
  String? error;
  bool busy = false, foreground = true;
  int generation = 0;
  Timer? timer;
  late final catalog = FarmacologicoCatalog.load();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(load());
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (foreground && !busy) unawaited(load());
    });
  }

  @override
  void dispose() {
    generation++;
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      generation++;
      setState(() {
        data = null;
        error = null;
        busy = false;
      });
    } else {
      unawaited(load());
    }
  }

  Future<void> load() async {
    final request = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final snapshot = await widget.store.workspace(widget.patient.id);
      if (mounted && request == generation && foreground) {
        setState(() => data = snapshot);
      }
    } catch (_) {
      if (mounted && request == generation) {
        setState(() {
          data = null;
          error =
              'No se pudo consultar el historial. Revisa conexión y permisos; no se muestran datos anteriores.';
        });
      }
    } finally {
      if (mounted && request == generation) setState(() => busy = false);
    }
  }

  Future<void> calculate() async {
    await load();
    if (!mounted || data?.canRecord != true || !foreground) return;
    try {
      final book = await catalog;
      if (!mounted || data?.canRecord != true || !foreground) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Dosis por principio activo')),
            body: FarmacologicoDoseScreen(
              catalog: book,
              records: widget.store,
              actorId: widget.actorId,
              patientSpecies: widget.patient.species,
              patient: (
                clinicId: widget.clinicId,
                patientId: widget.patient.id,
                patientName: widget.patient.name,
              ),
            ),
          ),
        ),
      );
      if (mounted && foreground) await load();
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'No se pudo abrir el catálogo. Vuelve a intentarlo.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Cálculos del paciente')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.patient.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Referencias y cálculos guardados. No son recetas ni registros de administración.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: busy ? null : load,
              child: const Text('Actualizar historial'),
            ),
            if (data?.canRecord == true)
              FilledButton(
                onPressed: busy ? null : calculate,
                child: const Text('Nuevo cálculo'),
              ),
          ],
        ),
        if (data != null && !data!.canRecord)
          const Text(
            'Puedes consultar los registros. Guardar un cálculo requiere permiso vigente e identidad profesional verificada.',
          ),
        if (data?.records.isEmpty == true)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Este paciente todavía no tiene cálculos guardados.'),
          ),
        if (data?.records.isNotEmpty == true) ...[
          Text(
            'Últimos ${data!.records.length} cálculos',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          for (final record in data!.records)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.principio,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      VetFormat.dateTimeFromIso(
                        record.createdAt.toIso8601String(),
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      record.resumen,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text('Peso usado: ${record.pesoKg} kg · ${record.especie}'),
                    Text('Pauta: ${record.dosisLiteral}'),
                    if (record.indicacion.isNotEmpty) Text(record.indicacion),
                    if (record.via.isNotEmpty) Text('Vía: ${record.via}'),
                    if (record.intervalo.isNotEmpty)
                      Text('Frecuencia: ${record.intervalo}'),
                    const SizedBox(height: 6),
                    Text(
                      record.cita.isEmpty
                          ? 'Fuente bibliográfica no especificada'
                          : record.cita,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (record.actorLabel.isNotEmpty)
                      Text(
                        'Registró: ${record.actorLabel}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ],
    ),
  );
}
