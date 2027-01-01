import '../../../core/telemetry/product_usage_consent_panel.dart';
import '../../../core/telemetry/product_usage_service.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../domain/dose_math_seed.dart';
import 'dose_input_review_screen.dart';
import 'dose_math_tools.dart';
import 'farmacologico_dose_screen.dart';
import '../../../core/widgets/app_heading_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/domain/clinic_membership.dart';
import '../data/catalog_repository.dart';
import '../data/personal_dose_repository.dart';
import '../domain/catalog.dart';
import 'dose_screen.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

/// OCR supports search and review. Printed values remain unconfirmed until
/// the person checks the original text, units and presentation.
String normalizeDoseLabel(String value) => normalizeDoseSearch(value);

List<DrugDose> doseLabelSuggestions(DoseCatalog catalog, String label) {
  final text = normalizeDoseLabel(label);
  if (text.isEmpty) return [];
  final padded = ' $text ';
  bool matches(String value) {
    final term = normalizeDoseLabel(value);
    return term.length >= 4 && padded.contains(' $term ');
  }

  return catalog.drugs
      .where(
        (drug) =>
            matches(drug.name) ||
            drug.presentations.any(
              (presentation) => matches(presentation.brand),
            ),
      )
      .toList(growable: false);
}

typedef DoseLabelReader = Future<String?> Function(ImageSource source);

/// Uses the local mobile camera/gallery and on-device ML Kit recognition.
/// Does not send the image or text to Supabase or an external AI service.
Future<String?> readDoseLabelOnDevice(ImageSource source) async {
  final captured = await ImagePicker().pickImage(
    source: source,
    imageQuality: 85,
    maxWidth: 2048,
    maxHeight: 2048,
  );
  if (captured == null) return null;
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(
      InputImage.fromFilePath(captured.path),
    );
    return result.text;
  } finally {
    await recognizer.close();
  }
}

class DoseLabelScannerScreen extends StatefulWidget {
  const DoseLabelScannerScreen({
    super.key,
    required this.member,
    this.personalRepository,
    this.offline = false,
    this.catalogRepository,
    this.reader,
  });

  final ClinicMembership member;
  final PersonalDoseRepository? personalRepository;
  final bool offline;
  final CatalogRepository? catalogRepository;
  final DoseLabelReader? reader;

  @override
  State<DoseLabelScannerScreen> createState() => _DoseLabelScannerScreenState();
}

class _DoseLabelScannerScreenState extends State<DoseLabelScannerScreen> {
  final search = TextEditingController();
  DoseCatalog? catalog;
  String recognizedText = '';
  String? message;
  bool busy = false;
  bool loading = true;

  bool get clinicalRole => const <ClinicRole>{
    ClinicRole.admin,
    ClinicRole.mvz,
  }.contains(widget.member.role);

  bool get supportsCamera =>
      widget.reader != null ||
      (!kIsWeb &&
          const <TargetPlatform>{
            TargetPlatform.android,
            TargetPlatform.iOS,
          }.contains(defaultTargetPlatform));

  @override
  void initState() {
    super.initState();
    if (clinicalRole) {
      loadCatalog();
    } else {
      loading = false;
    }
  }

  Future<void> loadCatalog() async {
    try {
      final found = await (widget.catalogRepository ?? AssetCatalogRepository())
          .load();
      if (mounted) {
        setState(() {
          catalog = found;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          message = 'No se pudo cargar el catálogo de dosis.';
        });
      }
    }
  }

  Future<void> capture(ImageSource source) async {
    if (busy || !clinicalRole || !supportsCamera) return;
    final observeText = ProductUsageScope.beginFeature(context, UsageFeature.ocrText);
    setState(() {
      busy = true;
      message = null;
      recognizedText = '';
    });
    try {
      final text = await (widget.reader ?? readDoseLabelOnDevice)(source);
      if (!mounted) return;
      if (text != null && text.trim().isNotEmpty) observeText?.call();
      setState(() {
        recognizedText = text?.trim() ?? '';
        if (text != null && recognizedText.isEmpty) {
          message =
              'No se encontró texto legible. Puedes tomar otra foto o '
              'buscar el fármaco manualmente.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'No se pudo leer la etiqueta. Revisa la cámara o los permisos '
              'y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reviewForQuickCalculation() async {
    final values = await Navigator.of(context).push<DoseMathSeed>(
      MaterialPageRoute(
        builder: (_) =>
            DoseInputReviewScreen(seed: suggestDoseMathInputs(recognizedText)),
      ),
    );
    if (values == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Cálculo rápido')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: DoseMathTools(
              initialInputs: values,
              showHeading: false,
              visualReference:
                  Theme.of(context).extension<WorkspaceStyle>()?.neumorphic ==
                  true,
            ),
          ),
        ),
      ),
    );
  }

  List<DrugDose> get results {
    final data = catalog;
    if (data == null) return [];
    final typed = search.text.trim();
    if (typed.isNotEmpty) return data.search(typed).take(20).toList();
    return doseLabelSuggestions(data, recognizedText).take(20).toList();
  }

  Future<void> choose(DrugDose drug) async {
    if (!clinicalRole || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Revisar dosis')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: DoseScreen(
              repository: widget.catalogRepository,
              personalRepository: widget.personalRepository,
              clinicId: widget.member.clinicId,
              userId: widget.member.userId,
              admin: widget.member.role == ClinicRole.admin,
              offline: widget.offline,
              initialDrug: drug,
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!clinicalRole) {
      return const Text(
        'La lectura para cálculos requiere acceso de MVZ o '
        'administrador.',
      );
    }
    final matches = results;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppPageHeading(
          title: 'Escanear etiqueta para dosis',
          screens: {'Escanear etiqueta para dosis', 'Escanear etiqueta'},
        ),
        const SizedBox(height: 6),
        Text(
          'Fotografía el nombre del medicamento o selecciona una imagen. '
          'El reconocimiento se hace en el dispositivo.',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        const SizedBox(height: 16),
        if (catalog != null && catalog!.drugs.isEmpty)
          OutlinedButton.icon(
            icon: const Icon(VetIcons.pills),
            label: const Text('Consultar catálogo por principio activo'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(
                    title: const Text('Dosis por principio activo'),
                  ),
                  body: const FarmacologicoDoseLoader(),
                ),
              ),
            ),
          ),
        Text('Cómo funciona', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        const _ScannerStep(
          number: 1,
          text: 'Toma una foto del nombre del medicamento o elige una imagen.',
        ),
        const _ScannerStep(
          number: 2,
          text: 'Revisa el texto reconocido; puede equivocarse.',
        ),
        const _ScannerStep(
          number: 3,
          text:
              'Busca en el catálogo o revisa los parámetros para un cálculo rápido.',
        ),
        const VetCallout(
          text:
              'Comprueba fármaco, especie, presentación, concentración, fuente '
              'y peso. Los parámetros leídos requieren confirmación explícita '
              'antes de trasladarlos al cálculo; siguen siendo una lectura '
              'de etiqueta, no una pauta clínica verificada.',
          icon: VetIcons.alertOctagon,
        ),
        if (!supportsCamera)
          const VetNote(
            text:
                'La lectura de imágenes requiere Android o iOS. Puedes buscar '
                'manualmente en el catálogo.',
            icon: VetIcons.info,
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: busy || !supportsCamera
                  ? null
                  : () => capture(ImageSource.camera),
              icon: const Icon(VetIcons.camera),
              label: const Text('Tomar foto de etiqueta'),
            ),
            OutlinedButton.icon(
              onPressed: busy || !supportsCamera
                  ? null
                  : () => capture(ImageSource.gallery),
              icon: const Icon(VetIcons.image),
              label: const Text('Elegir imagen'),
            ),
          ],
        ),
        if (busy || loading) const LinearProgressIndicator(),
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(message!),
          ),
        if (recognizedText.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Texto reconocido (sin verificar)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SelectableText(recognizedText),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : reviewForQuickCalculation,
            icon: const Icon(VetIcons.calculator),
            label: const Text('Revisar datos para cálculo rápido'),
          ),
        ],
        const SizedBox(height: 20),
        TextField(
          controller: search,
          decoration: const InputDecoration(
            labelText: 'Buscar fármaco o marca en el catálogo',
            prefixIcon: Icon(VetIcons.search),
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (!loading && catalog == null)
          const Text('Catálogo no disponible. No se pueden sugerir dosis.'),
        if (!loading &&
            catalog != null &&
            recognizedText.isNotEmpty &&
            matches.isEmpty &&
            search.text.trim().isEmpty)
          const Text(
            'La etiqueta no coincide con un registro conocido. '
            'Corrige la búsqueda manualmente; no se inventará una dosis.',
          ),
        if (matches.isNotEmpty) ...[
          Text(
            'Coincidencias para revisar',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final item in matches)
            ListTile(
              title: Text(item.name),
              subtitle: Text(
                '${item.species} · '
                '${item.evidence.verified ? 'Fuente verificada' : 'Sin verificar'}'
                ' · ${item.presentations.map((e) => e.brand).join(', ')}',
              ),
              trailing: const Icon(VetIcons.chevronRight),
              onTap: () => choose(item),
            ),
        ],
      ],
    );
  }
}

/// Paso numerado de «Cómo funciona»: círculo con el número y el texto al lado.
///
/// Sin esto los tres pasos eran párrafos seguidos del mismo peso que la
/// advertencia, y no se veía que fueran una secuencia.
class _ScannerStep extends StatelessWidget {
  const _ScannerStep({required this.number, required this.text});
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.primary.withValues(alpha: .12),
            ),
            child: Text(
              '$number',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
