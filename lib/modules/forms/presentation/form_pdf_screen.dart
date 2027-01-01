import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/record_typography.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../domain/form_models.dart';
import '../../../vet_ui/vet_icons.dart';

class FormPdfScreen extends StatefulWidget {
  const FormPdfScreen({
    super.key,
    required this.pdf,
    required this.title,
    this.confirm,
    this.receipt,
    this.signed = false,
    this.templatePreview = false,
    this.isReceipt = false,
    this.actionLabel = 'Confirmar y conservar PDF firmado',
    this.confirmLabel =
        'El tutor y el MVZ revisaron este PDF completo y confirman el contenido y sus firmas.',
  });
  final ReviewedPdf pdf;
  final String title;
  final Future<void> Function()? confirm;
  final Future<ReviewedPdf> Function()? receipt;
  final bool signed, templatePreview, isReceipt;
  final String confirmLabel;
  final String actionLabel;
  @override
  State<FormPdfScreen> createState() => _FormPdfScreenState();
}

class _FormPdfScreenState extends State<FormPdfScreen> {
  bool accepted = false, busy = false;
  String? error;
  Future<void> showReceipt() async {
    setState(() => busy = true);
    try {
      final receipt = await widget.receipt!();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => FormPdfScreen(
            pdf: receipt,
            title: 'Constancia de emisión',
            isReceipt: true,
            signed: true,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Constancia no disponible. Revisa permisos y conexión. Los documentos anteriores pueden carecer de constancia.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirm() async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.confirm!();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se confirmó la firma. Actualiza el documento antes de reintentar.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: VetNotice(
            icon: widget.signed ? VetIcons.documentCheck : VetIcons.document,
            kind: widget.signed
                ? VetBadgeKind.success
                : VetBadgeKind.information,
            text: widget.isReceipt
                ? "Firma y fecha de emisión vinculadas al PDF original."
                : widget.signed
                ? 'Firmado · Archivo original conservado'
                : widget.templatePreview
                ? 'Vista previa de referencia · Sin firma ni registro en el expediente.'
                : widget.confirm == null
                ? 'PDF para revisión · Pendiente de emisión.'
                : 'Vista previa · Este archivo exacto se conservará al confirmar.',
          ),
        ),
        Expanded(
          child: PdfPreview(
            build: (_) async => widget.pdf.bytes,
            canChangePageFormat: false,
            canChangeOrientation: false,
            allowPrinting: widget.signed,
            allowSharing: widget.signed,
            pdfFileName: widget.isReceipt
                ? 'VetDosis-constancia.pdf'
                : 'VetDosis-documento.pdf',
          ),
        ),
        if (widget.receipt != null)
          TextButton.icon(
            icon: const Icon(VetIcons.documentCheck),
            onPressed: busy ? null : showReceipt,
            label: const Text('Ver constancia de emisión'),
          ),
        if (widget.signed)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => Printing.sharePdf(
                        bytes: widget.pdf.bytes,
                        filename: widget.isReceipt
                            ? 'VetDosis-constancia.pdf'
                            : 'VetDosis-documento.pdf',
                      ),
                icon: const Icon(VetIcons.share),
                label: const Text('Enviar PDF por correo o WhatsApp'),
              ),
            ),
          ),
        if (widget.confirm != null) ...[
          CheckboxListTile(
            value: accepted,
            onChanged: busy
                ? null
                : (v) => setState(() => accepted = v ?? false),
            title: Text(widget.confirmLabel, style: context.recordDetail),
          ),
          if (error != null)
            Padding(padding: const EdgeInsets.all(8), child: Text(error!)),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton(
                onPressed: accepted && !busy ? confirm : null,
                child: Text(busy ? 'Confirmando…' : widget.actionLabel),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
