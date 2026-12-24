import 'package:flutter/material.dart';
import 'platform_usage_panel.dart';

/// Only aggregate metrics are accepted. Missing or malformed values never
/// become zero, and no user or clinical identifiers are displayed.
class PlatformGrowthPanel extends StatelessWidget {
  const PlatformGrowthPanel({super.key, required this.growth, this.usage});

  final Map<String, dynamic>? growth;
  final Map<String, dynamic>? usage;

  int? _count(Object? value) {
    if (value is int && value >= 0) return value;
    return null;
  }

  int? _metric(String name) => _count(growth?[name]);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final registered = _metric('registered');
    final confirmed = _metric('confirmed');
    final newUsers = _metric('new_7d');
    final betaUsers = _metric('linked_users_7d');
    final daily = _dailyRegistrations();
    final rawCut = growth?['measured_at'];
    final measuredAt = rawCut is String ? DateTime.tryParse(rawCut)?.toUtc() : null;
    final loginWindows = [
      ('24 horas', _metric('last_login_24h')),
      ('7 días', _metric('last_login_7d')),
      ('30 días', _metric('last_login_30d')),
    ];
    final largest = loginWindows.fold<int>(
      0,
      (maximum, item) => (item.$2 ?? 0) > maximum ? item.$2! : maximum,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Estadísticas de crecimiento',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'Toda la plataforma · datos agregados de Auth',
          style: theme.textTheme.bodySmall,
        ),
        if (measuredAt != null)
          Text(
            'Corte: ${measuredAt.toIso8601String().substring(0, 16).replaceFirst('T', ' ')} UTC',
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 12),
        if (growth == null)
          const Text('Estadísticas no disponibles. No significa cero actividad.')
        else ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 760
                  ? 4
                  : constraints.maxWidth >= 300
                  ? 2
                  : 1;
              final width =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final tile in [
                    ('registered', 'Cuentas registradas', registered,
                      Icons.people_outline),
                    ('confirmed', 'Cuentas confirmadas', confirmed,
                      Icons.verified_user_outlined),
                    ('new_7d', 'Registros nuevos · 7 días', newUsers,
                      Icons.person_add_alt_1_outlined),
                    ('linked_users_7d', 'Cuentas con sesión beta · 7 días',
                      betaUsers, Icons.phone_android),
                  ])
                    SizedBox(
                      width: width,
                      child: _MetricCard(
                        metricKey: tile.$1,
                        label: tile.$2,
                        value: tile.$3,
                        icon: tile.$4,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          _ChartCard(
            title: 'Últimos inicios de sesión',
            subtitle: 'Cuentas distintas por ventana · periodos acumulados que se solapan.',
            children: [
              for (final item in loginWindows)
                _MetricBar(
                  label: item.$1,
                  count: item.$2,
                  maximum: largest,
                  color: colors.primary,
                ),
            ],
          ),
          const SizedBox(height: 12),
          _ChartCard(
            title: 'Registros diarios',
            subtitle: 'Últimos 7 días calendario (UTC); hoy es parcial.',
            children: [
              if (daily == null)
                const Text('Historial diario no disponible.')
              else
                for (final day in daily)
                  _MetricBar(
                    label: day.$1,
                    count: day.$2,
                    maximum: daily.fold<int>(
                      0,
                      (maximum, row) => row.$2 > maximum ? row.$2 : maximum,
                    ),
                    color: colors.tertiary,
                  ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Una sesión de Auth no equivale a una apertura de la app ni a una instalación.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 20),
        Text('Métricas de uso', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        if (usage?['available'] == true)
          PlatformUsagePanel(data: usage!)
        else _ChartCard(
          title: 'Medición pendiente',
          subtitle: 'Todavía no hay eventos de producto disponibles para estos indicadores.',
          children: [
            for (final label in const [
              'Uso por módulo',
              'Usuarios activos y retención',
              'Visitas al portal y descargas verificadas',
              'Duración de sesiones y conversión',
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(label)),
                    const SizedBox(width: 12),
                    const Text('—', semanticsLabel: 'No disponible'),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  List<(String, int)>? _dailyRegistrations() {
    final raw = growth?['registrations_by_day'];
    if (raw is! List || raw.length != 7) return null;
    final rows = <(String, int)>[];
    for (final item in raw) {
      if (item is! Map) return null;
      final day = item['day'];
      final count = _count(item['registrations']);
      if (day is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
          DateTime.tryParse(day) == null || count == null) {
        return null;
      }
      rows.add((day.substring(5), count));
    }
    return rows;
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.metricKey,
    required this.label,
    required this.value,
    required this.icon,
  });

  final String metricKey, label;
  final int? value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(height: 8),
          Text(
            value?.toString() ?? '—',
            key: ValueKey('growth-$metricKey'),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title, subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(subtitle, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _MetricBar extends StatelessWidget {
  const _MetricBar({
    required this.label,
    required this.count,
    required this.maximum,
    required this.color,
  });

  final String label;
  final int? count;
  final int maximum;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 8),
            Text(count?.toString() ?? '—'),
          ],
        ),
        const SizedBox(height: 5),
        if (count != null)
          LinearProgressIndicator(
            value: maximum == 0 ? 0 : count! / maximum,
            color: color,
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            minHeight: 9,
            semanticsLabel: label,
            semanticsValue: count.toString(),
          ),
      ],
    ),
  );
}
