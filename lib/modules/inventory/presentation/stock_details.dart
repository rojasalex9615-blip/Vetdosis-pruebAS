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
        Text(
          "${p['nombre']} · ${p['presentacion']}",
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Disponible', style: theme.textTheme.labelLarge),
              Text(
                "${p['available_stock'] ?? p['stock']} $unit",
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text("Total: ${p['stock']} $unit"),
              Text(
                "Mínimo: ${p['stock_minimo']} · Reorden: ${p['reorder_point']}",
                style: theme.textTheme.bodySmall,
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
        Icons.calendar_today_outlined,
        colors.onSurfaceVariant,
      ),
    };
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          AccentGlow(
            color: accent,
            enabled:
                status == LotExpiry.expired || status == LotExpiry.within30,
            child: Icon(icon, size: 20, color: accent),
          ),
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
                  expiryLabel(lot),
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
