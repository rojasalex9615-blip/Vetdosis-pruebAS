import '../../../core/widgets/app_heading_scope.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/vet_format.dart';
import '../domain/financial_plan.dart';

class FinancialPlanningPanel extends StatefulWidget {
  const FinancialPlanningPanel({super.key});
  @override
  State<FinancialPlanningPanel> createState() => _FinancialPlanningPanelState();
}

class _FinancialPlanningPanelState extends State<FinancialPlanningPanel> {
  final form = GlobalKey<FormState>();
  static const labels = [
    'Ingresos estimados al mes',
    'Costos fijos al mes',
    'Costos variables al mes',
    'Depreciación mensual',
    'Inversión inicial en activos',
    'Fondos disponibles para el proyecto',
    'Reserva para imprevistos',
  ];
  final fields = List.generate(7, (_) => TextEditingController());
  FinancialPlan? result;
  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  String money(num cents) =>
      VetFormat.moneyFromCents(cents.round(), signed: true);
  void calculate() {
    if (!form.currentState!.validate()) return;
    final values = fields.map((f) => parsePlanAmount(f.text)!).toList();
    setState(
      () => result = FinancialPlan(
        income: values[0],
        fixedCosts: values[1],
        variableCosts: values[2],
        depreciation: values[3],
        investment: values[4],
        availableFunds: values[5],
        reserve: values[6],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!AppHeadingScope.owns(context, const {'Planeación financiera'}))
          Text(
            'Planeación financiera',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        const VetCard(
          glassPanel: true,
          accent: VetColors.brandSky,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VetSectionHeader(
                title: 'Simulador mensual · MXN',
                icon: VetIcons.trendingUp,
                accent: VetColors.violet,
              ),
              Text(
                'Los datos se borran al salir. La simulación no consulta ni modifica los movimientos de Caja.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Escribe los importes sin separadores de miles. Usa 0 cuando no corresponda.',
        ),
        for (var i = 0; i < fields.length; i++) ...[
          if (i == 0 || i == 4) ...[
            const SizedBox(height: 16),
            i == 0
                ? const VetSectionHeader(
                    title: 'Operación mensual',
                    icon: VetIcons.coins,
                    accent: VetColors.turquoise,
                    bareIcon: true,
                  )
                : const VetSectionHeader(
                    title: 'Capital y reserva',
                    icon: VetIcons.wallet,
                    accent: VetColors.violet,
                    bareIcon: true,
                  ),
            Text(
              i == 0
                  ? 'Usa el mismo mes para todos los datos. Separa la depreciación de los costos.'
                  : 'Incluye en la inversión solo activos como equipo e instalaciones. Excluye el fondo operativo y la reserva.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
          ],
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: fields[i],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: labels[i],
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: 'Ej. 0.00',
                errorMaxLines: 4,
                suffixText: 'MXN',
              ),
              validator: (value) => parsePlanAmount(value ?? '') == null
                  ? 'Introduce de 0 a 1000000000, con hasta 2 decimales.'
                  : null,
              onChanged: (_) {
                if (result != null) setState(() => result = null);
              },
            ),
          ),
        ],
        FilledButton.icon(
          onPressed: calculate,
          icon: const Icon(VetIcons.calculator, size: 18),
          label: const Text('Calcular escenario'),
        ),
        TextButton.icon(
          icon: const Icon(VetIcons.refresh, size: 17),
          onPressed: () {
            for (final field in fields) {
              field.clear();
            }
            form.currentState!.reset();
            setState(() => result = null);
          },
          label: const Text('Limpiar simulación'),
        ),
        if (result case final plan?) ...[
          WorkspacePanel(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Resultado del escenario',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Resultado estimado con los conceptos capturados: ${money(plan.estimatedResult)}',
                  ),
                  const Text(
                    'Ingresos − costos fijos − costos variables − depreciación.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Saldo operativo estimado de efectivo: ${money(plan.operatingCash)}',
                  ),
                  const Text(
                    'Ingresos − costos fijos − costos variables. Excluye depreciación.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Fondos adicionales estimados: ${money(plan.fundingGap)}',
                  ),
                  const Text(
                    'Inversión + un mes de costos en efectivo + reserva − fondos disponibles; '
                    'mínimo 0. No se restan ingresos que aún no se han cobrado.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    plan.breakEvenIncome == null
                        ? 'Punto de equilibrio: no estimable con estos ingresos y costos variables.'
                        : 'Ingresos mensuales de equilibrio: ${money(plan.breakEvenIncome!)}',
                  ),
                  const Text(
                    '(Costos fijos + depreciación) ÷ (1 − costos variables / ingresos). '
                    'Supone precios, proporción de costos variables y mezcla de ventas constantes.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    plan.investment == 0
                        ? 'Recuperación: no se capturó inversión inicial.'
                        : plan.recoveryMonths == null
                        ? 'Recuperación: no estimable con saldo operativo cero o negativo.'
                        : 'Recuperación simple de la inversión: ${plan.recoveryMonths!.toStringAsFixed(1)} meses',
                  ),
                  const Text(
                    'Inversión ÷ saldo operativo mensual positivo. Supone meses iguales '
                    'y cobro/pago dentro del mes; excluye reserva y financiación.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Estimaciones antes de impuestos, intereses, deuda y variaciones de capital '
            'de trabajo. No representan utilidad neta definitiva ni garantizan viabilidad.',
          ),
        ],
      ],
    ),
  );
}
