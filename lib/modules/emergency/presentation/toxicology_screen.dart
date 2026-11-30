import 'package:flutter/material.dart';

class ToxicologyScreen extends StatefulWidget {
  const ToxicologyScreen({super.key, required this.species});
  final String species;
  @override
  State<ToxicologyScreen> createState() => _ToxicologyScreenState();
}

class _ToxicologyScreenState extends State<ToxicologyScreen> {
  final fields = {
    for (final label in ['Agente sospechoso o confirmado', 'Producto y concentración',
      'Vía de exposición', 'Cantidad estimada y unidad', 'Fecha y hora de exposición',
      'Manifestaciones clínicas', 'Pruebas diagnósticas', 'Actuaciones realizadas',
      'Respuesta y seguimiento'])
      label: TextEditingController(),
  };
  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void finish() {
    final values = <String, String>{
      for (final entry in fields.entries)
        if (entry.value.text.trim().isNotEmpty) entry.key: entry.value.text.trim(),
    };
    if (values.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registra al menos un dato de exposición o hallazgo.')));
      return;
    }
    Navigator.pop(context, <String, Object>{
      'kind': 'toxicology',
      'observed_at': DateTime.now().toUtc().toIso8601String(),
      'fields': values,
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Toxicología e intoxicaciones')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text(widget.species),
      const Text('Registro descriptivo. No identifica automáticamente el tóxico ni prescribe tratamiento.'),
      for (final entry in fields.entries)
        TextField(controller: entry.value, maxLines: 2,
          decoration: InputDecoration(labelText: entry.key)),
      const SizedBox(height: 16),
      FilledButton(onPressed: finish, child: const Text('Continuar con borrador')),
    ]),
  );
}
