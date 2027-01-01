import 'package:flutter/material.dart';

/// Aggregate, opt-in product metrics; never displays identifiers or arbitrary
/// server strings. Missing results are unknown, not zero.
class PlatformUsagePanel extends StatefulWidget {
  const PlatformUsagePanel({super.key, required this.data});
  final Map<String, dynamic> data;

  @override
  State<PlatformUsagePanel> createState() => _PlatformUsagePanelState();
}

class _PlatformUsagePanelState extends State<PlatformUsagePanel> {
  String selected = 'external';
  static const classes = {
    'external': 'Externas',
    'test': 'Pruebas',
    'internal': 'Internas',
    'unknown': 'Sin clasificar',
  };
  static const modules = {
    'catalog': 'Vademécum', 'calculator': 'Calculadoras',
    'assistant': 'Asistente IA', 'patients': 'Pacientes', 'agenda': 'Agenda',
    'hospital': 'Hospitalización', 'inventory': 'Inventario', 'cash': 'Caja',
    'group_i': 'Grupo I', 'emergency': 'Urgencias', 'rcp': 'RCP',
    'anesthesia': 'Anestesia', 'toxicology': 'Toxicología',
    'production': 'Producción', 'exotics': 'Exóticos', 'scanner': 'Escáner',
  };

  static const features = {
    'feature_dictation_text': 'Dictado con texto recibido',
    'feature_ocr_text': 'OCR con texto reconocido',
    'feature_calculation_result': 'Cálculo con resultado local',
    'feature_calculation_blocked': 'Cálculo bloqueado o no válido',
    'feature_ai_send_done': 'Envío del asistente completado',
    'feature_local_tool_open': 'Herramienta local abierta (asistente o ayuda)',
    'feature_local_record_saved': 'Alta local guardada (asistente o ayuda)',
  };

  int? _count(Object? raw) => raw is int && raw >= 0 ? raw : null;

  Iterable<Map<dynamic,dynamic>> _rows(String key) {
    final raw = widget.data[key];
    return raw is List ? raw.whereType<Map>() : const [];
  }

  Map<dynamic,dynamic>? _unique(Iterable<Map<dynamic,dynamic>> rows) {
    final list = rows.toList();
    return list.length == 1 ? list.single : null;
  }

  Widget _metric(String label, Object? raw) => Padding(
    padding: const EdgeInsets.symmetric(vertical:4),
    child: Row(children: [
      Expanded(child: Text(label)),
      const SizedBox(width:12),
      Text(_count(raw)?.toString() ?? '—'),
    ]),
  );

  Widget _retention(int day) {
    final row = _unique(_rows('retention').where(
      (item) => item['class'] == selected && item['day_offset'] == day,
    ));
    final mature = _count(row?['mature_accounts']);
    final returned = _count(row?['returned_accounts']);
    final ratio = mature != null && returned != null && mature > 0 && returned <= mature
        ? returned/mature : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical:6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,children:[
        Text(ratio != null ? 'D$day · $returned/$mature (${(ratio * 100).toStringAsFixed(0)}%)' :
          'D$day · ${mature == 0 ? "Sin cohorte madura" : "Sin medición"}'),
        if (ratio != null) LinearProgressIndicator(value: ratio),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final row = _unique(_rows('counts').where((item) => item['class'] == selected));
    final rawModules = row?['module_accounts'];
    final moduleRows = rawModules is List ? rawModules.whereType<Map>().where(
      (m) => modules.containsKey(m['module']) && _count(m['accounts']) != null,
    ).toList() : const <Map>[];
    final featureRows = rawModules is List ? rawModules.whereType<Map>().where(
      (m) => features.containsKey(m['module']) && _count(m['accounts']) != null,
    ).toList() : const <Map>[];
    final maxAccounts = moduleRows.fold<int>(0,(a,m) {
      final count = _count(m['accounts'])!;
      return count > a ? count : a;
    });
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,children:[
        Text('Uso voluntario · 30 días UTC',style: theme.textTheme.titleMedium),
        const Text('Hoy parcial. Sólo cuentas que autorizaron analítica.'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: selected,
          decoration: const InputDecoration(labelText:'Tipo de cuenta'),
          items: [
            for(final entry in classes.entries)
              DropdownMenuItem(value:entry.key,child:Text(entry.value)),
          ],
          onChanged:(value) {
            if (value != null) setState(() => selected = value);
          },
        ),
        const SizedBox(height:12),
        if (selected == 'external')
          const Text('No incluye pruebas, cuentas internas ni cuentas sin clasificar.'),
        _metric('Cuentas consentidas',row?['consented_accounts']),
        _metric('Activas hoy (DAU)',row?['active_1d']),
        _metric('Activas 7 días (WAU)',row?['active_7d']),
        _metric('Activas 30 días (MAU)',row?['active_30d']),
        _metric('Sesiones observadas',row?['sessions_observed']),
        _metric('Instancias nativas nuevas observadas',row?['native_first_observed']),
        _metric('Instancias web nuevas observadas',row?['web_first_observed']),
        const Text('Las instancias observadas no son instalaciones verificadas.'),
        const SizedBox(height:12),
        Text('Retención · retorno en día exacto',style:theme.textTheme.titleSmall),
        const Text('Primera sesión observada en el ciclo de consentimiento; sólo días UTC completos.'),
        for(final day in const [1,7,30]) _retention(day),
        const SizedBox(height:12),
        Text('Cuentas por módulo',style:theme.textTheme.titleSmall),
        if(rawModules is! List)
          const Text('Sin medición')
        else if(moduleRows.isEmpty)
          Text(rawModules.isEmpty ? 'Sin aperturas registradas' : 'Sin medición')
        else
          for(final module in moduleRows) ...[
            _metric(modules[module['module']]!,module['accounts']),
            LinearProgressIndicator(value:maxAccounts==0 ? 0 : _count(module['accounts'])!/maxAccounts),
          ],
        const SizedBox(height:12),
        Text('Funciones observadas · cuentas distintas',style:theme.textTheme.titleSmall),
        const Text('Texto recibido o reconocido; no equivale a guardado ni validación clínica.'),
        if (featureRows.isEmpty)
          const Text('Sin observaciones disponibles')
        else
          for (final feature in featureRows)
            _metric(features[feature['module']]!,feature['accounts']),
        const SizedBox(height:12),
        const Text('Instalaciones certificadas, duración, conversiones enlazadas y visitas web: medición independiente pendiente.'),
      ]),
    );
  }
}
