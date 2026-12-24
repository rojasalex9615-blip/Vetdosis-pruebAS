import 'dart:async';

import 'package:flutter/material.dart';

import 'product_usage_consent_panel.dart';
import 'product_usage_service.dart';

/// Local allowlist. The route label never leaves the device; only the enum
/// goes to the consent-gated daily module presence RPC.
UsageModule? productUsageModuleForScreen(String screen) => switch (screen) {
  'Vademécum' => UsageModule.catalog,
  'Cálculo rápido' || 'Consulta rápida de dosis' || 'Dosis por principio activo'
      || 'Operaciones de dosis' || 'Cálculos clínicos' => UsageModule.calculator,
  'Asistente IA' => UsageModule.assistant,
  'Pacientes' => UsageModule.patients,
  'Agenda' || 'Agenda telefónica' => UsageModule.agenda,
  'Hospitalización' => UsageModule.hospital,
  'Inventario' => UsageModule.inventory,
  'Caja' => UsageModule.cash,
  'Urgencias y cuidados críticos' => UsageModule.emergency,
  'Anestesia y analgesia' => UsageModule.anesthesia,
  'Producción y grandes especies' || 'Dashboard Pecuario'
      || 'Producción pecuaria' => UsageModule.production,
  'Exóticos' || 'Dashboard Exóticos' => UsageModule.exotics,
  'Escanear etiqueta para dosis' || 'Escanear producto' => UsageModule.scanner,
  _ => null,
};

/// Observes a mounted, authorized module view; it is not evidence of a
/// completed task or successful clinical operation.
class ProductUsageRoutePresence extends StatefulWidget {
  const ProductUsageRoutePresence({
    super.key, required this.module, required this.child,
  });
  final UsageModule? module;
  final Widget child;

  @override
  State<ProductUsageRoutePresence> createState() => _ProductUsageRoutePresenceState();
}

class _ProductUsageRoutePresenceState extends State<ProductUsageRoutePresence> {
  ProductUsageService? _service;
  int _revision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final service = ProductUsageScope.maybeOf(context);
    if (identical(service, _service)) return;
    _service = service;
    _schedule();
  }

  @override
  void didUpdateWidget(covariant ProductUsageRoutePresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.module != widget.module) _schedule();
  }

  void _schedule() {
    final revision = ++_revision;
    final service = _service;
    final module = widget.module;
    if (service == null || module == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (!mounted || revision != _revision || !identical(_service, service)
          || lifecycle != null && lifecycle != AppLifecycleState.resumed) {
        return;
      }
      unawaited(service.record(module));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
