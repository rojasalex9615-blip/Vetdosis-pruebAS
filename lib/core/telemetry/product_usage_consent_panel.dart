import 'package:flutter/material.dart';
import 'product_usage_service.dart';

class ProductUsageScope extends InheritedWidget {
  const ProductUsageScope({
    super.key,
    required this.service,
    required super.child,
  });

  final ProductUsageService? service;

  static ProductUsageService? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ProductUsageScope>()?.service;

  /// Called from an interaction handler; never establishes a widget dependency.
  static void Function()? beginFeature(BuildContext context, UsageFeature feature) =>
      context.getInheritedWidgetOfExactType<ProductUsageScope>()
          ?.service?.beginFeature(feature);

  static void Function(UsageCalculationOutcome)? beginCalculation(
    BuildContext context,
  ) => context.getInheritedWidgetOfExactType<ProductUsageScope>()
      ?.service?.beginCalculation();

  @override
  bool updateShouldNotify(ProductUsageScope oldWidget) =>
      !identical(service, oldWidget.service);
}

/// This separate consent panel is optional, not a gate to clinical access.
class ProductUsageConsentPanel extends StatefulWidget {
  const ProductUsageConsentPanel({super.key, required this.service});
  final ProductUsageService service;

  @override
  State<ProductUsageConsentPanel> createState() => _ProductUsageConsentPanelState();
}

class _ProductUsageConsentPanelState extends State<ProductUsageConsentPanel> {
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _busy = true);
    final service = widget.service;
    await service.refresh();
    if (!mounted || !identical(service, widget.service)) return;
    setState(() => _busy = false);
  }

  Future<void> _choose(bool accept) async {
    if (_busy) return;
    final service = widget.service;
    final notice = service.notice;
    if (accept && notice == null) return;
    setState(() { _busy = true; _message = null; });
    final result = accept
        ? await service.accept(version: notice!.version, hash: notice.hash)
        : await service.withdraw();
    if (accept && result && mounted && identical(service, widget.service) &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      // The authenticated shell is already in the foreground when the user
      // accepts. Observe this opening, not only the next resume.
      await service.foreground();
    }
    if (!mounted || !identical(service, widget.service)) return;
    setState(() {
      _busy = false;
      _message = accept
          ? (result ? 'Analítica autorizada.' : 'No se confirmó la autorización.')
          : (result ? 'Analítica desactivada.' :
              'Captura detenida; retirada pendiente. Vuelve a intentarlo al conectar.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final notice = service.notice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Analítica de uso opcional',
            style: Theme.of(context).textTheme.titleLarge),
        const Text('Tu decisión no limita las funciones clínicas de VetDosis.'),
        Text(service.granted ? 'Autorizada' : 'Desactivada'),
        if (notice != null) ...[
          Text('Aviso: ${notice.version}'),
          SelectableText(notice.text),
          FilledButton(
            onPressed: _busy || service.withdrawalPending || service.granted
                ? null : () => _choose(true),
            child: const Text('Autorizar analítica'),
          ),
        ] else
          const Text('No hay un aviso analítico publicado disponible.'),
        OutlinedButton(
          onPressed: _busy ? null : () => _choose(false),
          child: const Text('No autorizar o retirar permiso'),
        ),
        TextButton(
          onPressed: _busy ? null : _reload,
          child: const Text('Actualizar estado'),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message != null) Text(_message!, semanticsLabel: _message),
      ],
    );
  }
}
