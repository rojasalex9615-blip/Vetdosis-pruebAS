import '../../../core/widgets/brand_progress.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';

const guideSteps = <(String, String, String)>[
  (
    '1. Elige tu espacio',
    'Usa tu espacio personal o la clínica de tu equipo. Los roles vienen de tu cuenta.',
    'Mi cuenta',
  ),
  (
    '2. Personaliza tu experiencia',
    'Elige una de las cinco paletas y apariencia clara u oscura.',
    'Ajustes',
  ),
  (
    '3. Conoce tus herramientas',
    'Explora las funciones y sus límites antes de cargar datos reales.',
    'Producto y costos',
  ),
  (
    '4. Revisa tu perfil y formatos',
    'Captura tus datos profesionales y revisa membrete, permisos y plantillas antes de emitir documentos.',
    'Receta',
  ),
  (
    '5. Registra tu primer paciente',
    'Captura datos con consentimiento y revisa el expediente. No agregamos pacientes de prueba automáticamente.',
    'Pacientes',
  ),
  (
    '6. Configura IA y revisa el plan',
    'La clave y el modelo son opcionales. Decide qué contexto compartir y consulta tu plan.',
    'Planes',
  ),
  (
    '7. Encuentra ayuda',
    'Reporta problemas, adjunta archivos y consulta el seguimiento de soporte.',
    'Ayuda y soporte',
  ),
];

IconData _stepIcon(int index) => switch (index) {
  0 => VetIcons.userCircle,
  1 => VetIcons.palette,
  2 => VetIcons.info,
  3 => VetIcons.document,
  4 => VetIcons.paw,
  5 => VetIcons.robot,
  6 => VetIcons.help,
  _ => VetIcons.compass,
};

Color _stepAccent(int index) => const [
  VetColors.brandAqua, VetColors.lilac, VetColors.brandSky,
  VetColors.pink, VetColors.mint, VetColors.violet, VetColors.cyan,
][index % 7];

class GuidedStartScreen extends StatefulWidget {
  const GuidedStartScreen({
    super.key,
    required this.scope,
    required this.onNavigate,
  });
  final String scope;
  final void Function(String) onNavigate;
  @override
  State<GuidedStartScreen> createState() => _GuidedStartScreenState();
}

class _GuidedStartScreenState extends State<GuidedStartScreen> {
  Set<int> done = {};
  bool loaded = false;
  String? error;
  String get storageKey => 'guided_start_v1_${widget.scope}';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final values = p.getStringList(storageKey) ?? [];
      if (mounted) {
        setState(() {
          done = values.map(int.tryParse).whereType<int>().toSet();
          loaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loaded = true;
          error = 'No se pudo recuperar tu progreso.';
        });
      }
    }
  }

  Future<void> mark(int i, bool value) async {
    final next = {...done};
    value ? next.add(i) : next.remove(i);
    try {
      final p = await SharedPreferences.getInstance();
      if (!await p.setStringList(storageKey, next.map((v) => '$v').toList())) {
        throw StateError('save');
      }
      if (mounted) {
        setState(() {
          done = next;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'No se pudo guardar el progreso en este dispositivo.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = guideSteps.length;
    final completedCount = done.length;
    final progress = total > 0 ? (completedCount / total).clamp(0.0, 1.0) : 0.0;
    final isAllDone = completedCount >= total;
    final compact = MediaQuery.sizeOf(context).width < 365;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AccentIcon(VetIcons.compass, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Inicio guiado',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Avanza a tu ritmo. Marcar un paso indica que lo revisaste; no verifica una configuración ni cambia tus permisos. Puedes volver a esta guía cuando quieras.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AccentGlow(
          color: theme.colorScheme.primary,
          radius: 24,
          emphasis: 0.45,
          child: VetCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tu avance de configuración',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: VetStatusBadge(
                        label: isAllDone
                            ? 'Completado'
                            : '${(progress * 100).round()}% listo',
                        kind: isAllDone
                            ? VetBadgeKind.success
                            : VetBadgeKind.information,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    PawProgress(value: progress, size: 36, label: 'Guía revisada'),
                    const SizedBox(width: 8),
                    Expanded(child: BrandProgressBar(value: progress)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${done.length} de ${guideSteps.length} pasos revisados · Progreso guardado solo en este dispositivo.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!loaded) ...[
          const SizedBox(height: 12),
          const BrandProgressBar(),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          VetCallout(
            text: error!,
            kind: VetBadgeKind.danger,
            icon: VetIcons.alertTriangle,
          ),
        ],
        const SizedBox(height: 16),
        for (var i = 0; i < guideSteps.length; i++) ...[
          _GuideStepCard(
            index: i,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact) ...[
                  Text(
                    guideSteps[i].$1,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: done.contains(i) ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    guideSteps[i].$2,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant, height: 1.4,
                    ),
                  ),
                  Semantics(
                    label: guideSteps[i].$1,
                    child: CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: done.contains(i),
                      onChanged: !loaded ? null : (v) => mark(i, v ?? false),
                      title: const Text('Revisado'),
                    ),
                  ),
                ] else
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: done.contains(i),
                  onChanged: !loaded ? null : (v) => mark(i, v ?? false),
                  title: Text(
                    guideSteps[i].$1,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: done.contains(i)
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      guideSteps[i].$2,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: VetSurfaceAction(
                    onPressed: () => widget.onNavigate(guideSteps[i].$3),
                    icon: VetIcons.arrowForward,
                    label: 'Abrir',
                    accent: _stepAccent(i),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// The artwork is intentionally cut at the card's left edge; it never
/// takes focus or affects the text/checkbox layout.
class _GuideStepCard extends StatelessWidget {
  const _GuideStepCard({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final surface = theme.colorScheme.surface;
    final colors = <(Color, Color)>[
      (const Color(0xffc7b5e9), const Color(0xffa7e4e7)),
      (const Color(0xffe8bbdf), const Color(0xffc6c6ef)),
      (const Color(0xffafd7ee), const Color(0xffb2e5df)),
      (const Color(0xffeed0e4), const Color(0xffc5d8f3)),
      (const Color(0xffb6e7d6), const Color(0xffc8d6f0)),
      (const Color(0xffc7b5e9), const Color(0xffc2e6ed)),
      (const Color(0xffb3e1ed), const Color(0xffd7c8ed)),
    ];
    final (a, b) = colors[index % colors.length];
    Color tint(Color color) => Color.alphaBlend(
      color.withValues(alpha: dark ? .13 : .62), surface);
    // Reserve a fixed proportion of the phone-width card for the visible
    // half of the glyph. Long descriptions cannot grow the icon without bound.
    final compact = MediaQuery.sizeOf(context).width < 365;
    final enlargedText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final glyphSize = enlargedText ? 76.0 : (compact ? 92.0 : 162.0);
    final textInset = enlargedText ? 66.0 : (compact ? 78.0 : 134.0);
    return VetCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Ink(
          decoration: BoxDecoration(
            gradient: highContrast ? null : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [tint(a), tint(b)],
            ),
          ),
          child: Stack(
            children: [
              if (!highContrast)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: LayoutBuilder(builder: (context, constraints) {
                        final size = glyphSize;
                        return Stack(
                          clipBehavior: Clip.hardEdge,
                          children: [
                            Positioned(
                              left: -size * .28,
                              top: (constraints.maxHeight - size) / 2,
                              child: SizedBox.square(
                                key: ValueKey('guide-masked-icon-$index'),
                                dimension: size,
                                child: Transform.rotate(
                                  angle: .07,
                                  child: Icon(
                                    _stepIcon(index),
                                    size: size,
                                    color: _stepAccent(index).withValues(alpha: dark ? .48 : .58),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(highContrast ? 14 : textInset, 12, 14, 12),
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FirstStepsBanner extends StatefulWidget {
  const FirstStepsBanner({
    super.key,
    required this.scope,
    required this.onOpen,
  });
  final String scope;
  final VoidCallback onOpen;
  @override
  State<FirstStepsBanner> createState() => _FirstStepsBannerState();
}

class _FirstStepsBannerState extends State<FirstStepsBanner> {
  bool visible = false;
  String get storageKey => 'guided_start_invitation_v1_${widget.scope}';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted) setState(() => visible = !(p.getBool(storageKey) ?? false));
    } catch (_) {
      if (mounted) setState(() => visible = true);
    }
  }

  Future<void> dismiss() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(storageKey, true);
    } catch (_) {}
    if (mounted) setState(() => visible = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AccentGlow(
        color: theme.colorScheme.primary,
        radius: 24,
        emphasis: 0.5,
        child: VetCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(VetIcons.compass, size: 22, color: VetColors.brandSky),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bienvenido: configura tu espacio paso a paso',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Revisa la guía antes de comenzar. Puedes retomarla desde el menú.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: widget.onOpen,
                    icon: const Icon(VetIcons.compass, size: 16),
                    label: const Text('Comenzar guía'),
                  ),
                  TextButton(
                    onPressed: dismiss,
                    child: const Text('Más tarde'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
