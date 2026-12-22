import 'package:flutter/material.dart';
import 'product_usage_service.dart';

/// Mount only after loading a reviewed, published notice from the backend.
/// The parent must recreate this widget and service when the account changes.
class ProductUsageConsentPanel extends StatefulWidget {
  const ProductUsageConsentPanel({super.key, required this.service,
    required this.noticeText, required this.noticeVersion,
    required this.noticeHash});
  final ProductUsageService service;
  final String noticeText;
  final String noticeVersion;
  final String noticeHash;

  @override
  State<ProductUsageConsentPanel> createState() => _ProductUsageConsentPanelState();
}

class _ProductUsageConsentPanelState extends State<ProductUsageConsentPanel> {
  bool _busy = false;
  String? _message;

  Future<void> _choose(bool accept) async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
    final service = widget.service;
    final result = accept
        ? await service.accept(version: widget.noticeVersion, hash: widget.noticeHash)
        : await service.withdraw();
    if (!mounted || service != widget.service) return;
    setState(() {
      _busy = false;
      _message = accept
          ? (result ? 'Analítica autorizada.' : 'No se pudo confirmar la autorización.')
          : (result ? 'Analítica desactivada.' : 'Captura detenida en esta sesión. Retirada pendiente de confirmar; vuelve a intentarlo.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final validNotice = widget.noticeText.trim().isNotEmpty &&
        widget.noticeVersion.isNotEmpty && widget.noticeHash.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Analítica de uso opcional', style: Theme.of(context).textTheme.titleLarge),
        const Text('Tu decisión no limita las funciones clínicas de VetDosis.'),
        if (validNotice) Text(widget.noticeText),
        if (validNotice)
          FilledButton(onPressed: _busy ? null : () => _choose(true),
            child: const Text('Autorizar analítica')),
        OutlinedButton(onPressed: _busy ? null : () => _choose(false),
          child: const Text('No autorizar o retirar permiso')),
        if (_busy) const LinearProgressIndicator(),
        if (_message != null) Text(_message!, semanticsLabel: _message),
      ],
    );
  }
}
