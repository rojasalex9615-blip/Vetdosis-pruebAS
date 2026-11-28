import 'package:flutter/material.dart';
import '../domain/dose_math_seed.dart';
import '../domain/quantity.dart';

/// No data leaves this review until explicitly confirmed; edits reset approval.
class DoseInputReviewScreen extends StatefulWidget {
  const DoseInputReviewScreen({super.key, required this.seed, this.validate});
  final DoseMathSeed seed;
  final Future<bool> Function()? validate;
  @override
  State<DoseInputReviewScreen> createState() => _DoseInputReviewScreenState();
}

class _DoseInputReviewScreenState extends State<DoseInputReviewScreen> {
  late final weight = TextEditingController(text: widget.seed.weight);
  late final dose = TextEditingController(text: widget.seed.dose);
  late final concentration = TextEditingController(
    text: widget.seed.concentration,
  );
  bool confirmed = false, busy = false;
  String? error;
  @override
  void dispose() {
    weight.dispose();
    dose.dispose();
    concentration.dispose();
    super.dispose();
  }

  Future<void> accept() async {
    if (!confirmed || busy) return;
    setState(() => busy = true);
    try {
      for (final input in [weight.text, dose.text, concentration.text]) {
        if (input.trim().isNotEmpty && !Quantity.parse(input).positive) {
          throw const FormatException(
            'Los valores deben ser mayores que cero.',
          );
        }
      }
      if ([
        weight.text,
        dose.text,
        concentration.text,
      ].every((v) => v.trim().isEmpty)) {
        throw const FormatException(
          'Captura al menos un dato para trasladarlo.',
        );
      }
      if (widget.validate != null && !await widget.validate!()) {
        throw const FormatException(
          'El peso o los permisos cambiaron. Selecciona al paciente nuevamente.',
        );
      }
      if (!mounted) return;
      if (!confirmed) {
        throw const FormatException(
          'Los datos cambiaron. Revísalos y confírmalos de nuevo.',
        );
      }
      Navigator.pop(
        context,
        DoseMathSeed(
          weight: weight.text.trim(),
          dose: dose.text.trim(),
          concentration: concentration.text.trim(),
          sourceText: widget.seed.sourceText,
          patientName: widget.seed.patientName,
          recordedWeight: widget.seed.recordedWeight,
        ),
      );
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No fue posible comprobar los datos. Vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Revisar datos')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.seed.patientName != null)
          Text(
            'Paciente: ${widget.seed.patientName}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        const Text(
          'Comprueba cada valor con la etiqueta o el registro original. Corrige las lecturas equivocadas y deja vacío lo que no esté confirmado.',
        ),
        const SizedBox(height: 12),
        const Text(
          'La concentración se muestra en mg/mL solo cuando la conversión es inequívoca. Comprueba también esa conversión con el original.',
        ),
        if (widget.seed.sourceText.isNotEmpty)
          ExpansionTile(
            initiallyExpanded: true,
            tilePadding: EdgeInsets.zero,
            title: const Text('Texto o registro original'),
            children: [SelectableText(widget.seed.sourceText)],
          ),
        const SizedBox(height: 12),
        for (final field in [
          (weight, 'Peso del paciente (kg)'),
          (dose, 'Dosis indicada (mg/kg)'),
          (concentration, 'Concentración (mg/mL)'),
        ]) ...[
          TextField(
            controller: field.$1,
            readOnly: widget.seed.recordedWeight && field.$1 == weight,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: field.$2),
            onChanged: (_) => setState(() {
              confirmed = false;
              error = null;
            }),
          ),
          const SizedBox(height: 12),
        ],
        const Text(
          'Se trasladan parámetros para una operación matemática. Esto no verifica una pauta ni autoriza su administración.',
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: confirmed,
          title: const Text(
            'Revisé los valores, unidades y presentación; son correctos',
          ),
          onChanged: busy ? null : (v) => setState(() => confirmed = v == true),
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: !confirmed || busy ? null : accept,
          child: Text(busy ? 'Comprobando…' : 'Usar datos confirmados'),
        ),
      ],
    ),
  );
}
