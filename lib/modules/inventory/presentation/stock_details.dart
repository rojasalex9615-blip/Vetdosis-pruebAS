import '../../../core/widgets/workspace_panel.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../domain/inventory_models.dart';

class StockSummary extends StatelessWidget {
  const StockSummary({super.key, required this.product});
  final Map<String, dynamic> product;
  @override
  Widget build(BuildContext context) {
    final p = product;
    final theme = Theme.of(context);
    final unit = p['stock_unit'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _StockIcon(
              icon: p['m8_kind'] == 'farmaco'
                  ? Icons.medication_outlined
                  : Icons.inventory_2_outlined,
              accent: p['m8_kind'] == 'farmaco'
                  ? theme.colorScheme.tertiary
                  : theme.colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "${p['nombre']}",
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    [
                      if (p['m8_kind'] == 'farmaco') 'Fármaco',
                      p['presentacion'],
                    ].join(' · '),
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Disponible', style: theme.textTheme.labelLarge),
              Text(
                p['available_stock'] == null
                    ? 'Sin dato'
                    : "${p['available_stock']} $unit",
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                p['stock'] == null
                    ? 'Total: sin dato'
                    : "Total: ${p['stock']} $unit",
              ),
              const Divider(height: 18),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  Text(
                    "Mínimo: ${p['stock_minimo'] ?? '—'}",
                    style: theme.textTheme.labelMedium,
                  ),
                  Text(
                    "Reorden: ${p['reorder_point'] ?? '—'}",
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (p['low_stock'] == true || p['reorder'] == true)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: VetNotice(
              text: 'Revisar resurtimiento',
              icon: Icons.inventory_2_outlined,
              kind: VetBadgeKind.warning,
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class StockLot extends StatelessWidget {
  const StockLot({
    super.key,
    required this.lot,
    required this.unit,
    this.onAdjust,
  });
  final Map<String, dynamic> lot;
  final String unit;
  final VoidCallback? onAdjust;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = lotExpiry(lot);
    final dark = theme.brightness == Brightness.dark;
    final (icon, accent) = switch (status) {
      LotExpiry.expired => (Icons.block_rounded, colors.error),
      LotExpiry.within30 => (
        Icons.alarm_rounded,
        dark ? const Color(0xffffce79) : const Color(0xff854800),
      ),
      LotExpiry.within60 => (
        Icons.event_outlined,
        dark ? const Color(0xffc5bbff) : const Color(0xff54429a),
      ),
      LotExpiry.missing => (Icons.event_busy_outlined, colors.onSurfaceVariant),
      LotExpiry.current => (
        Icons.event_available_outlined,
        lot['days'] is int ? colors.primary : colors.onSurfaceVariant,
      ),
    };
    final glow =
        theme.extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final light = dark ? accent : Color.lerp(accent, Colors.white, .42)!;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glow ? null : accent.withValues(alpha: dark ? .08 : .045),
        gradient: glow
            ? RadialGradient(
                center: Alignment.centerLeft,
                radius: 2.2,
                colors: [
                  light.withValues(alpha: .23),
                  light.withValues(alpha: .04),
                ],
              )
            : null,
        boxShadow: glow
            ? [BoxShadow(color: light.withValues(alpha: .13), blurRadius: 12)]
            : null,
        border: Border(
          left: BorderSide(color: accent.withValues(alpha: .7), width: 3),
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _StockIcon(icon: icon, accent: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Lote ${lot['lote']} · ${lot['cantidad']} $unit",
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  status == LotExpiry.current && lot['days'] is! int
                      ? 'Caducidad: ${lot['caducidad']}'
                      : expiryLabel(lot),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (status != LotExpiry.current && status != LotExpiry.missing)
                  Text(
                    "Caducidad: ${lot['caducidad']}",
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          if (onAdjust != null)
            IconButton(
              onPressed: onAdjust,
              tooltip: 'Ajustar lote',
              icon: const Icon(VetIcons.noteEdit),
            ),
        ],
      ),
    );
  }
}

class _StockIcon extends StatelessWidget {
  const _StockIcon({required this.icon, required this.accent});
  final IconData icon;
  final Color accent;
  @override
  Widget build(BuildContext context) =>
      Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true &&
          !MediaQuery.highContrastOf(context)
      ? VetIconBox(icon: icon, accent: accent, size: 40, softGlyphGlow: true)
      : AccentGlow(
          color: accent,
          radius: 12,
          emphasis: .45,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
        );
}
