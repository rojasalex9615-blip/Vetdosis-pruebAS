import 'package:flutter/foundation.dart' show kIsWeb;
import 'launch_catalog_panel.dart';
import '../domain/product_catalog.dart';
import 'package:flutter/material.dart';

import '../../../core/widgets/brand_gradient.dart';
import '../../../core/localization/ui_copy.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../auth/presentation/auth_screen.dart';
import '../../auth/presentation/auth_view_model.dart';
import 'clinic_highlights.dart';
import 'welcome_intro_video.dart';
import '../../../vet_ui/vet_icons.dart';

/// Public product entry shown before authentication.
///
/// Three horizontal slides: welcome with the brand and access buttons, a
/// product description, and the plans for the closed beta.
class PublicWelcomeScreen extends StatefulWidget {
  const PublicWelcomeScreen({
    super.key,
    required this.auth,
    this.initialAccess,
    this.onLanguageChanged,
  });
  final String? initialAccess;
  final ValueChanged<String>? onLanguageChanged;

  final AuthViewModel? auth;

  @override
  State<PublicWelcomeScreen> createState() => _PublicWelcomeScreenState();
}

class _PublicWelcomeScreenState extends State<PublicWelcomeScreen> {
  static const int _pageCount = 3;
  static const _footer =
      'Las referencias y respuestas asistidas requieren revisión veterinaria.';

  final _controller = PageController();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    final access =
        widget.initialAccess ??
        (kIsWeb ? Uri.base.queryParameters['acceso'] : null);
    if (access != 'ingresar' && access != 'registro') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          widget.auth == null ||
          widget.auth!.signedIn ||
          widget.auth!.recoveringPassword ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _openAccess(context, register: access == 'registro');
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openAccess(BuildContext context, {bool register = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AuthScreen(
          model: widget.auth,
          configured: widget.auth != null,
          initialRegister: register,
          onLanguageChanged: widget.onLanguageChanged,
        ),
      ),
    );
  }

  void _turn(int delta) {
    _controller.animateToPage(
      (_page + delta).clamp(0, _pageCount - 1).toInt(),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide =
        MediaQuery.sizeOf(context).width >= 900 &&
        MediaQuery.textScalerOf(context).scale(16) <= 22;
    Widget slide(List<Widget> children) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          children: children,
        ),
      ),
    );
    return AccessBackdrop(
      child: Scaffold(
        backgroundColor: AccessBackdrop.appliesTo(context)
            ? Colors.transparent
            : null,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 980 : 680),
              child: Column(
                children: [
                  if (widget.onLanguageChanged != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: UiLanguageSelector(onChanged: widget.onLanguageChanged!),
                    ),
                  if (context.uiEnglish)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Text(uiEnglishScopeNotice, textAlign: TextAlign.center),
                    ),
                  Expanded(
                    child: PageView(
                      controller: _controller,
                      onPageChanged: (page) => setState(() => _page = page),
                      children: [
                        if (wide)
                          Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(40),
                              child: Row(
                                children: [
                                  const Expanded(child: WelcomeIntroVideo()),
                                  const SizedBox(width: 48),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: _accessChildren(theme),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          slide([
                            const WelcomeIntroVideo(),
                            const SizedBox(height: 18),
                            ..._accessChildren(theme),
                          ]),
                        slide(_descriptionChildren(theme)),
                        slide(_plansChildren(theme)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(
                      children: [
                        Flexible(
                          child: _page > 0
                              ? FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: TextButton(
                                    onPressed: () => _turn(-1),
                                    child: Text(context.ui('Anterior')),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (var i = 0; i < _pageCount; i++)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  child: Icon(
                                    VetIcons.dot,
                                    size: i == _page ? 10 : 8,
                                    color: i == _page
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outlineVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Flexible(
                          child: _page < _pageCount - 1
                              ? FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: FilledButton.tonal(
                                    onPressed: () => _turn(1),
                                    child: Text(context.ui('Siguiente')),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                    child: Text(
                      context.ui(_footer),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // La animación ya trae el logotipo y el lema, así que aquí no se repite la
  // marca estática: debajo va el titular, que es lo que lee el lector de
  // pantalla, y enseguida los dos accesos.
  List<Widget> _accessChildren(ThemeData theme) => [
    Text(
      context.ui('Bienvenido a VetDosis'),
      textAlign: TextAlign.center,
      style: theme.textTheme.headlineMedium,
    ),
    const SizedBox(height: 10),
    Text(
      context.ui('Dosis, expedientes y equipo de tu clínica, en un solo lugar.'),
      textAlign: TextAlign.center,
      style: theme.textTheme.titleMedium?.copyWith(color: VetColors.muted),
    ),
    const SizedBox(height: 22),
    // Los dos van sin alto forzado, con los 40 de Material 3. A 48 se veian
    // hinchados y desparejos frente al resto de botones de la app, que si
    // usan el valor por omision.
    FilledButton.icon(
      onPressed: () => _openAccess(context),
      icon: const Icon(VetIcons.login),
      label: Text(context.ui('Iniciar sesión')),
    ),
    const SizedBox(height: 10),
    OutlinedButton(
      onPressed: widget.auth == null
          ? null
          : () => _openAccess(context, register: true),
      child: Text(context.ui('Crear cuenta')),
    ),
    const SizedBox(height: 16),
  ];

  List<Widget> _descriptionChildren(ThemeData theme) => [
    VetSectionHeader(
      title: context.ui('Qué incluye VetDosis Pro'),
      subtitle: context.ui('Lo que ya puedes usar en la beta cerrada.'),
      large: true,
    ),
    _GroupLabel(context.ui('Especies')),
    // Las tres iban en turquesa, menta y cian: 172°, 178° y 186° de matiz, o
    // sea 14° entre las tres, y a ese paso los cuadros se leen como el mismo
    // color repetido. Se reparten por la rueda dejando el aqua de marca en la
    // especie principal: 178°, 242° y 326°.
    _FeatureCard(
      icon: VetIcons.paw,
      accent: VetColors.turquoise,
      title: context.ui('Pequeñas especies'),
      description: context.ui('Perro y gato, con dosis por peso y por especie.'),
    ),
    _FeatureCard(
      icon: VetIcons.tractor,
      accent: VetColors.violet,
      title: context.ui('Producción animal'),
      description:
          context.ui('Aves, bovinos, ovinos/caprinos, porcinos, peces, abejas y equinos, con herramientas por especie.'),
    ),
    _FeatureCard(
      icon: VetIcons.leaf,
      accent: VetColors.pink,
      title: context.ui('Exóticos'),
      description:
          context.ui('Herramientas y registros para exóticos y silvestres, según permisos.'),
    ),
    const SizedBox(height: 18),
    _GroupLabel(context.ui('Administración clínica')),
    const ClinicHighlights(),
    const SizedBox(height: 4),
    _GroupLabel(context.ui('Próximamente')),
    _SoonList([for (final feature in comingSoonFeatures) context.ui(feature.$1)]),
    const SizedBox(height: 16),
  ];

  List<Widget> _plansChildren(ThemeData theme) => [
    const LaunchCatalogPanel(showRoadmap: false),
    const SizedBox(height: 16),
  ];
}

/// Rótulo que abre un grupo de tarjetas dentro de una lámina.
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: VetColors.muted,
        letterSpacing: 1.1,
      ),
    ),
  );
}

/// Tarjeta de una capacidad: cuadro de ícono tintado, título y apoyo.
class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: VetCard(
        accent: accent,
        glassPanel: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VetIconBox(icon: icon, accent: accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: VetColors.muted,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lista de lo que aún no está, en una sola tarjeta para no competir en peso
/// visual con las capacidades que ya se pueden usar.
class _SoonList extends StatelessWidget {
  const _SoonList(this.items);

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return VetCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  const Icon(VetIcons.clock, size: 20, color: VetColors.muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(item, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
