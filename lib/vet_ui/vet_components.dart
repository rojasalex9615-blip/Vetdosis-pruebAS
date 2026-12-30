import '../core/widgets/contrast.dart';
import '../core/widgets/app_heading_scope.dart';
import '../core/widgets/accent_glow.dart';
import '../core/widgets/neu_identity.dart';
import '../core/widgets/workspace_panel.dart';
import 'package:flutter/material.dart';

import 'vet_theme.dart';
import 'vet_icons.dart';

enum VetActionStyle { primary, secondary, neutral, destructive }

enum VetBadgeKind { information, success, warning, danger, unverified }

/// The clinical calculator reference uses soft pastel icon plates in light Neu.
/// Keep the dark and classic icon colors exactly as before.
bool _pastelNeuIcon(BuildContext context) {
  final theme = Theme.of(context);
  return theme.brightness == Brightness.light &&
      theme.extension<WorkspaceStyle>()?.neumorphic == true;
}

Color _pastelIconPlate(Color accent, Color surface) =>
    Color.alphaBlend(accent.withValues(alpha: .26), surface);

Color _pastelIconInk(Color accent, Color plate) =>
    readableOn(Color.lerp(accent, const Color(0xFF445362), .32)!, plate);

/// Optional brand finish for navigation and dashboard summaries. Clinical
/// cards and disabled actions retain their neutral surface.
class VetAccentSurfaceStyle {
  const VetAccentSurfaceStyle(this.gradient, this.border);
  final LinearGradient gradient;
  final Color border;
}

/// Mix the existing section accent into the active surface without replacing
/// the graphite base. The grouped panel has a pearly, two-tone glass look;
/// an individual action uses only its own accent. No blur on embedded cards.
VetAccentSurfaceStyle? vetAccentSurfaceStyle(
  BuildContext context,
  Color? accent, {
  bool panel = false,
}) {
  final theme = Theme.of(context);
  if (accent == null ||
      theme.extension<WorkspaceStyle>()?.neumorphic != true) {
    return null;
  }
  final dark = theme.brightness == Brightness.dark;
  final scheme = theme.colorScheme;
  final surface = scheme.surface;
  Color tint(Color color, double amount) {
    // Preserve the readability of the existing secondary copy, including
    // when the user changes their theme palette.
    for (var i = 0; i < 8; i++) {
      final blended = Color.alphaBlend(color.withValues(alpha: amount), surface);
      if (contrastRatio(scheme.onSurfaceVariant, blended) >= 4.5 &&
          contrastRatio(scheme.onSurface, blended) >= 4.5) {
        return blended;
      }
      amount *= .7;
    }
    return surface;
  }

  return VetAccentSurfaceStyle(
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        tint(accent, dark ? (panel ? .20 : .045) : .19),
        tint(panel ? VetColors.brandLilac : accent, dark ? (panel ? .10 : .015) : .08),
      ],
    ),
    accent.withValues(alpha: dark ? (panel ? .53 : .08) : .32),
  );
}

/// Pearl in light mode, tinted glass only on the dark Neu surface.
bool useDarkNeuGlass(BuildContext context) {
  final theme = Theme.of(context);
  return theme.brightness == Brightness.dark &&
      theme.extension<WorkspaceStyle>()?.neumorphic == true &&
      !MediaQuery.highContrastOf(context);
}

class VetCard extends StatelessWidget {
  const VetCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.accent,
    this.glassPanel = false,
    this.frosted = false,
    this.watermarkIcon,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? accent;
  final bool glassPanel;
  /// Neutral glass for repeated list items, without a blur layer per row.
  final bool frosted;
  final IconData? watermarkIcon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    // El orden importa, y antes estaba mal: el Material recortaba DENTRO del
    // padding con el radio exterior, asi que la curva de la esquina mordia la
    // caja de contenido. El primer hijo perdia su esquina superior izquierda y
    // «Tu agenda» se pintaba como «Íu agenda». Medido: de 26 filas de la
    // primera linea, 24 quedaban fuera del recorte.
    //
    // Ahora, de fuera adentro: la sombra, que debe quedar FUERA del recorte o
    // se corta; el recorte, sobre el borde real de la tarjeta; y dentro la
    // superficie con su borde y el padding, que es lo que separa el contenido
    // de las curvas. El recorte sigue existiendo para que las ondas del
    // InkWell no se salgan, que es para lo que estaba.
    final forma = BorderRadius.circular(radius);
    // VetCard no era neu, y es la tarjeta que mas se usa (16 sitios: las
    // tarjetas de Secciones, Produccion, Porcinos, Agenda y Operaciones).
    // Llevaba UNA sombra abajo a la derecha, que es la elevacion de Material,
    // y encima un borde visible. Resultado: se dibujaba con un trazo y una
    // sombra plana en medio de una pantalla que se levanta con relieve, y por
    // eso se veia como de otro sistema.
    //
    // En neu pasa al par de sombras del sistema y pierde el trazo. El borde no
    // se quita, se vuelve transparente: ocupa 1 px y de el salia el padding
    // efectivo de 17 en vez de 16, asi que borrarlo moveria el contenido de
    // las 16 tarjetas y las pruebas de ancho que ya existen.
    //
    // El clasico se queda exactamente como estaba: es otro estilo, no una
    // version a medias de este.
    final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true;
    final frost = frosted && neu && accent == null && !MediaQuery.highContrastOf(context);
    final finish = frost
        ? VetAccentSurfaceStyle(
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [Color(0x107DDCEB), Color(0x04FFFFFF), Color(0x10BBA4FF)]
                  : const [Color(0x75FFFFFF), Color(0x26EDF5FF), Color(0x23B6BAF8)],
            ),
            Colors.white.withValues(alpha: dark ? .11 : .55),
          )
        : vetAccentSurfaceStyle(context, accent, panel: glassPanel);
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: forma,
        boxShadow: neu
            ? neuShadows(dark, depth: frost ? 1.1 : 1)
            : [
                BoxShadow(
                  color: dark ? Colors.black26 : VetColors.softShadow,
                  offset: const Offset(3, 4),
                  blurRadius: 10,
                ),
              ],
      ),
      // La superficie va en el propio Material, no en un Container de dentro.
      // ListTile pinta su fondo y sus ondas sobre el Material mas cercano, asi
      // que un color intermedio se los tapa, y el framework lo detecta
      // (_debugCheckBackgroundIsHidden salta con cualquier DecoratedBox
      // intermedio de color opaco). El de aqui dentro lleva solo el borde, que
      // no cuenta como fondo.
      child: Material(
        color: frost
            ? theme.colorScheme.surface.withValues(alpha: .91)
            : theme.colorScheme.surface,
        borderRadius: forma,
        clipBehavior: Clip.antiAlias,
        child: finish == null
            ? Container(
                padding: padding,
                decoration: BoxDecoration(
                  borderRadius: forma,
                  border: Border.all(
                    color: neu
                        ? Colors.transparent
                        : theme.colorScheme.outlineVariant,
                  ),
                ),
                child: child,
              )
            : Ink(
                padding: padding,
                decoration: BoxDecoration(
                  borderRadius: forma,
                  gradient: finish.gradient,
                  border: Border.all(color: finish.border),
                ),
                child: watermarkIcon == null || frost
                    ? child
                    : Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (!MediaQuery.highContrastOf(context))
                            PositionedDirectional(
                              end: -55,
                              bottom: -46,
                              child: ExcludeSemantics(
                                child: IgnorePointer(
                                  child: Icon(
                                    watermarkIcon,
                                    size: 112,
                                    color: accent!.withValues(alpha: dark ? .10 : .075),
                                  ),
                                ),
                              ),
                            ),
                          child,
                        ],
                      ),
              ),
      ),
    );
    return finish == null || frost
        ? card
        : AccentGlow(
            color: accent!,
            radius: radius,
            emphasis: glassPanel ? .65 : (dark ? .07 : .42),
            child: card,
          );
  }
}

/// Secondary action with the same Neu relief as the surrounding card.
class VetSurfaceAction extends StatelessWidget {
  const VetSurfaceAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.accent,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onPressed != null &&
        theme.extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final button = TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: enabled ? TextButton.styleFrom(
        foregroundColor: theme.colorScheme.onSurface,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ) : null,
    );
    return enabled ? VetCard(
      radius: 18,
      padding: EdgeInsets.zero,
      accent: accent,
      glassPanel: true,
      child: button,
    ) : button;
  }
}

/// Compact, accessible groups instead of long stacks of action buttons.
class VetActionGrid extends StatelessWidget {
  const VetActionGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final two = bounds.maxWidth >= 292 &&
          bounds.maxWidth.isFinite &&
          MediaQuery.textScalerOf(context).scale(14) <= 19;
      final width = bounds.maxWidth.isFinite
          ? (bounds.maxWidth - (two ? 8 : 0)) / (two ? 2 : 1)
          : 260.0;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final child in children)
            SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class VetActionButton extends StatelessWidget {
  const VetActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = VetActionStyle.primary,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final VetActionStyle style;
  final bool loading;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final branded = style == VetActionStyle.primary &&
        Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true;
    final (background, foreground) = switch (style) {
      VetActionStyle.primary => (colors.primary, colors.onPrimary),
      VetActionStyle.secondary => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      VetActionStyle.neutral => (colors.surfaceContainerLow, colors.onSurface),
      VetActionStyle.destructive => (colors.error, colors.onError),
    };
    return AccentGlow(
      color: background,
      enabled: !loading && onPressed != null && style != VetActionStyle.neutral,
      emphasis: .8,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: branded ? null : background,
          backgroundBuilder: branded ? null : plainButtonLayer,
          elevation: 0,
          shadowColor: Colors.transparent,
          foregroundColor: branded ? null : foreground,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (icon != null)
              Icon(icon, size: 20),
            if (icon != null || loading) const SizedBox(width: 8),
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}

class VetStatusBadge extends StatelessWidget {
  const VetStatusBadge({
    super.key,
    required this.label,
    this.kind = VetBadgeKind.information,
  });
  final String label;
  final VetBadgeKind kind;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (kind) {
      VetBadgeKind.information => Theme.of(context).colorScheme.primary,
      VetBadgeKind.success => dark ? VetColors.darkSuccess : VetColors.success,
      VetBadgeKind.warning =>
        dark ? const Color(0xFFFFD580) : VetColors.warning,
      VetBadgeKind.danger => Theme.of(context).colorScheme.error,
      VetBadgeKind.unverified => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: .28)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// Luz dentro de la placa, limitada por el contraste con el símbolo.
RadialGradient? iconPlateGlow(BuildContext context, Color plate, Color ink) {
  final theme = Theme.of(context);
  if (theme.brightness != Brightness.dark ||
      theme.extension<AccentGlowStyle>()?.enabled != true) {
    return null;
  }
  var strength = .25;
  while (strength > .01) {
    final center = Color.lerp(plate, ink, strength)!;
    if (contrastRatio(ink, center) >= 3) {
      return RadialGradient(
        radius: .68,
        colors: [center, Color.lerp(plate, center, .68)!, plate],
        stops: const [0, .48, 1],
      );
    }
    strength *= .8;
  }
  return null;
}

/// Luz concentrada en el glifo, dentro del halo exterior de la placa.
List<Shadow>? _glyphGlow(BuildContext context, Color accent) {
  final theme = Theme.of(context);
  if (theme.brightness != Brightness.dark ||
      theme.extension<AccentGlowStyle>()?.enabled != true) {
    return null;
  }
  final light = vividAccent(accent);
  return [
    Shadow(color: light.withValues(alpha: .48), blurRadius: 5),
    Shadow(color: light.withValues(alpha: .29), blurRadius: 14),
  ];
}

class VetModuleTile extends StatelessWidget {
  const VetModuleTile({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.accent = VetColors.turquoise,
    this.highContrastIcon = false,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color accent;
  final bool highContrastIcon;
  final VoidCallback? onTap;

  Color _iconPlate(BuildContext context) => _pastelNeuIcon(context)
      ? _pastelIconPlate(accent, Theme.of(context).colorScheme.surface)
      : Color.alphaBlend(
          accent.withValues(alpha: .15),
          Theme.of(context).colorScheme.surface,
        );

  @override
  Widget build(BuildContext context) => VetCard(
    padding: EdgeInsets.zero,
    radius: 20,
    accent: onTap == null ? null : accent,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 112),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AccentGlow(
                  color: accent,
                  radius: 14,
                  emphasis: Theme.of(context).brightness == Brightness.dark ? .76 : 1,
                  enabled: onTap != null,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: highContrastIcon || _pastelNeuIcon(context)
                          ? _iconPlate(context)
                          : accent.withValues(alpha: .15),
                      gradient: onTap == null
                          ? null
                          : iconPlateGlow(
                              context,
                              _iconPlate(context),
                              highContrastIcon
                                  ? readableOn(vividAccent(accent), _iconPlate(context))
                                  : vividAccent(accent),
                            ),
                      borderRadius: BorderRadius.circular(14),
                      // Neu ya pinta su halo en AccentGlow. No sumar otro
                      // resplandor fijo que haga el claro tan fuerte como el
                      // oscuro. El estilo Clasico conserva su decoracion.
                      boxShadow:
                          Theme.of(context)
                                  .extension<AccentGlowStyle>()
                                  ?.enabled ==
                              true
                          ? null
                          : [
                              BoxShadow(
                                color: vividAccent(accent).withValues(
                                  alpha: .34,
                                ),
                                blurRadius: 18,
                                spreadRadius: 1,
                              ),
                            ],
                    ),
                    child: Icon(
                      icon,
                      shadows: onTap == null ? null : _glyphGlow(context, accent),
                      color: _pastelNeuIcon(context)
                          ? _pastelIconInk(accent, _iconPlate(context))
                          : highContrastIcon
                          ? readableOn(vividAccent(accent), _iconPlate(context))
                          : vividAccent(accent),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class VetPracticeSelector extends StatelessWidget {
  const VetPracticeSelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });
  final int selected;
  final ValueChanged<int> onChanged;
  static const labels = ['Pequeñas especies', 'Exóticos', 'Producción'];
  static const icons = [VetIcons.paw, VetIcons.rabbit, VetIcons.tractor];
  @override
  Widget build(BuildContext context) => Row(
    children: List.generate(3, (i) {
      final active = i == selected;
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(right: i == 2 ? 0 : 8),
          child: Semantics(
            selected: active,
            button: true,
            label: labels[i],
            child: Material(
              color: active
                  ? VetColors.lavender.withValues(alpha: .22)
                  : Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => onChanged(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 84),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: active ? VetColors.purple : VetColors.softShadow,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AccentIcon(
                        icons[i],
                        enabled: active,
                        emphasis: .75,
                        color: active ? VetColors.purple : VetColors.turquoise,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        labels[i],
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: active
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }),
  );
}

class VetKpiCard extends StatelessWidget {
  const VetKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent = VetColors.purple,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  @override
  Widget build(BuildContext context) => VetCard(
    radius: 16,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    child: Column(
      children: [
        AccentIcon(icon, color: accent, size: 24),
        const SizedBox(height: 7),
        Text(value, style: Theme.of(context).textTheme.titleLarge),
        Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

/// Cuadro tintado con ícono para el icono de un módulo, sección o especie.
class VetIconBox extends StatelessWidget {
  const VetIconBox({
    super.key,
    required this.icon,
    this.accent = VetColors.turquoise,
    this.size = 44,
    this.softGlyphGlow = false,
    this.softPastel = false,
  });
  final IconData icon;
  final Color accent;
  final double size;
  final bool softGlyphGlow, softPastel;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final glow = softGlyphGlow && !MediaQuery.highContrastOf(context) &&
        theme.extension<AccentGlowStyle>()?.enabled == true;
    final pastel = _pastelNeuIcon(context);
    final soft = softPastel && pastel && !MediaQuery.highContrastOf(context);
    final plate = soft
        ? Color.alphaBlend(accent.withValues(alpha: .17), surface)
        : pastel
        ? _pastelIconPlate(accent, surface)
        : Color.alphaBlend(accent.withValues(alpha: .18), surface);
    final vivid = pastel
        ? _pastelIconInk(accent, plate)
        : readableOn(vividAccent(accent), plate);
    return AccentGlow(
      color: accent,
      enabled: !softGlyphGlow || !MediaQuery.highContrastOf(context),
      radius: size * .32,
      emphasis: soft ? .70 : theme.brightness == Brightness.dark ? .76 : 1,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: plate,
          gradient: iconPlateGlow(context, plate, vivid),
          borderRadius: BorderRadius.circular(size * .32),
        ),
        child: Icon(
          icon,
          color: vivid,
          size: size * .52,
          shadows: glow && theme.brightness == Brightness.light
              ? [Shadow(color: accent.withValues(alpha: .28), blurRadius: 5)]
              : softGlyphGlow && MediaQuery.highContrastOf(context) ? null : _glyphGlow(context, accent),
        ),
      ),
    );
  }
}

/// A tinted glyph with no plate; opt-in so existing clinical/semantic
/// indicators and numbered steps retain their original visual treatment.
class VetBareIcon extends StatelessWidget {
  const VetBareIcon({super.key, required this.icon, required this.accent, this.size = 28, this.glow = false});
  final IconData icon;
  final Color accent;
  final double size;
  final bool glow;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    return Icon(icon, size: size, color: readableOn(vividAccent(accent), surface),
      shadows: glow && !MediaQuery.highContrastOf(context)
          ? [Shadow(color: accent.withValues(alpha: theme.brightness == Brightness.dark ? .34 : .24), blurRadius: 9)]
          : null);
  }
}

/// Color is reserved for explicitly established empty states, not a failed
/// query or a claim of data availability.
class VetEmptyGradient extends StatelessWidget {
  const VetEmptyGradient({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true;
    final dark = theme.brightness == Brightness.dark;
    final surface = theme.colorScheme.surface;
    Color tint(Color c) => Color.alphaBlend(c.withValues(alpha: dark ? .22 : .56), surface);
    return VetCard(
      padding: EdgeInsets.zero,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          gradient: !neu || MediaQuery.highContrastOf(context) ? null : LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [tint(const Color(0xffb7a9ef)), tint(const Color(0xffb3d8f5)), tint(const Color(0xff8dd9d9))],
          ),
        ),
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

/// Título de pantalla o de bloque con una línea de apoyo opcional.
/// Con [icon] el encabezado lleva delante un cuadro tintado, que es lo que
/// permite encontrar donde empieza cada bloque sin leerlo. En una pantalla
/// larga —Caja, Formatos— el ojo salta de cuadro en cuadro; sin el hay que
/// recorrer el texto para saber si una linea es titulo o parrafo.
///
/// [step] pinta el numero dentro del cuadro en lugar del icono, para las
/// pantallas que van por pasos numerados.
class VetSectionHeader extends StatelessWidget {
  const VetSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.large = false,
    this.icon,
    this.step,
    this.accent,
    this.bareIcon = false,
  }) : assert(
         icon == null || step == null,
         'El cuadro pinta el numero o el icono, no los dos.',
       );
  final String title;
  final String? subtitle;
  final bool large;

  /// Icono del cuadro tintado que abre el bloque.
  final IconData? icon;

  /// Numero del paso, si el bloque es un paso de un recorrido.
  final int? step;

  /// Tono del cuadro. Por omision el primario del tema.
  final Color? accent;
  final bool bareIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (large && AppHeadingScope.owns(context, {title})) {
      return subtitle == null
          ? const SizedBox.shrink()
          : Text(subtitle!, style: theme.textTheme.bodySmall);
    }
    final textTheme = theme.textTheme;
    // El apoyo no lleva el gris fijo de antes: sobre el fondo oscuro
    // #201F25 ese gris queda en 3.6:1, por debajo del minimo de texto. El del
    // esquema se adapta a los dos modos.
    final supportColor = theme.colorScheme.onSurfaceVariant;
    final boxAccent = accent ?? theme.colorScheme.primary;
    final titleStyle = large ? textTheme.headlineSmall : textTheme.titleMedium;
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: titleStyle),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          // La indicacion va chica y en otro tono, no solo en otra linea.
          // Con el mismo cuerpo y el mismo gris que el resto, el titulo y su
          // explicacion se leian como un bloque y no como dos cosas.
          Text(
            subtitle!,
            style: textTheme.bodySmall?.copyWith(color: supportColor),
          ),
        ],
      ],
    );
    final boxSize = large ? 44.0 : 36.0;
    final Widget? box = switch ((icon, step)) {
      (final IconData i, _) => bareIcon ? VetBareIcon(icon: i, accent: boxAccent, size: boxSize * .78) : VetIconBox(
        icon: i,
        accent: boxAccent,
        size: boxSize,
      ),
      (_, final int n) => Container(
        width: boxSize,
        height: boxSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: boxAccent.withValues(alpha: .15),
          borderRadius: BorderRadius.circular(boxSize * .32),
        ),
        child: Text(
          '$n',
          style: textTheme.titleMedium?.copyWith(color: boxAccent),
        ),
      ),
      _ => null,
    };
    // Un paso numerado en Neu es una tarjeta, como en las referencias:
    // el cuadro y el titulo arriba, y la explicacion debajo a todo el
    // ancho en vez de apretada junto al cuadro. Los bloques sin numero
    // siguen siendo un titulo suelto.
    if (step != null &&
        box != null &&
        theme.extension<WorkspaceStyle>()?.neumorphic == true) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: VetCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  box,
                  const SizedBox(width: 14),
                  Expanded(child: Text(title, style: textTheme.titleLarge)),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 12),
                Text(
                  subtitle!,
                  style: textTheme.bodyMedium?.copyWith(color: supportColor),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: box == null
          ? texts
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                box,
                const SizedBox(width: 12),
                Expanded(child: texts),
              ],
            ),
    );
  }
}

/// Aviso con ícono para notas de contexto, límites o accesos no habilitados.
class VetNotice extends StatelessWidget {
  const VetNotice({
    super.key,
    required this.text,
    this.icon = VetIcons.info,
    this.kind = VetBadgeKind.information,
  });
  final String text;
  final IconData icon;
  final VetBadgeKind kind;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (kind) {
      VetBadgeKind.information => scheme.primary,
      // Aclarados en modo oscuro: los tonos de marca medidos sobre blanco
      // quedaban por debajo del contraste mínimo como texto.
      VetBadgeKind.success => VetColors.successOn(context),
      VetBadgeKind.warning => VetColors.warningOn(context),
      VetBadgeKind.danger => scheme.error,
      VetBadgeKind.unverified => scheme.onSurfaceVariant,
    };
    final vivid = vividAccent(color);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: .22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccentGlow(
            color: vivid,
            radius: 8,
            emphasis: 0.7,
            child: Icon(icon, size: 20, color: vivid),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

/// Un valor de referencia con su procedencia.
///
/// Un mismo dato clinico suele tener mas de una referencia legitima segun la
/// fuente, la edad o el manejo: la frecuencia cardiaca del perro adulto no es
/// la del cachorro, y la lactancia porcina son 21 dias en NRC 2012 y 28 en el
/// ciclo de clase. Mezclarlas en una sola cifra pierde informacion; elegir una
/// por el usuario decide por el. Se muestran todas, cada una con su cita.
class VetReferenceValue {
  const VetReferenceValue(this.value, {this.qualifier, this.source});

  /// El rango o la cifra, ya formateado: «60 – 140 lpm», «21 d».
  final String value;

  /// A que caso aplica, si no es el general: «Cachorros», «Razas gigantes».
  final String? qualifier;

  /// De donde sale este valor en concreto, no el bloque entero.
  final String? source;
}

/// Un dato con sus referencias.
class VetReferenceRow {
  const VetReferenceRow({
    required this.label,
    required this.values,
    this.icon,
    this.note,
  });
  final String label;
  final List<VetReferenceValue> values;
  final IconData? icon;
  final String? note;
}

/// Tarjeta de valores de referencia, para mostrar bajo un resultado.
///
/// La cita va en letra pequena y pegada a su valor, no al pie de la tarjeta:
/// con una sola nota al final no se sabe que dato viene de donde, que es justo
/// lo que hay que poder distinguir cuando las fuentes no concuerdan.
class VetReferenceCard extends StatelessWidget {
  const VetReferenceCard({
    super.key,
    required this.title,
    required this.rows,
    this.subtitle,
    this.badge = 'Valores de referencia',
    this.badgeKind = VetBadgeKind.unverified,
  });
  final String title;
  final String? subtitle;
  final List<VetReferenceRow> rows;
  final String? badge;
  final VetBadgeKind badgeKind;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tenue = Theme.of(context).colorScheme.onSurfaceVariant;
    return VetCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.titleMedium),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: textTheme.bodySmall?.copyWith(color: tenue),
                      ),
                    ],
                  ],
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                VetStatusBadge(label: badge!, kind: badgeKind),
              ],
            ],
          ),
          const SizedBox(height: 12),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (row.icon != null) ...[
                        Icon(row.icon, size: 18, color: tenue),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(row.label, style: textTheme.titleSmall),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  for (final ref in row.values)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, left: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                if (ref.qualifier != null)
                                  TextSpan(
                                    text: '${ref.qualifier}: ',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: tenue,
                                    ),
                                  ),
                                TextSpan(
                                  text: ref.value,
                                  style: textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          if (ref.source != null)
                            Text(
                              ref.source!,
                              style: textTheme.labelSmall?.copyWith(
                                color: tenue,
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (row.note != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      row.note!,
                      style: textTheme.bodySmall?.copyWith(color: tenue),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Fila de dato: etiqueta a la izquierda (gris medio, normal) y valor a la
/// derecha (color fuerte, semibold).
///
/// Es el nivel 1 de la jerarquía visual. Antes cada pantalla ponía la
/// etiqueta y el valor como dos `Text` seguidos del mismo tamaño y color, así
/// que «Semana desde 2026-11-16» y una aclaración se leían igual. Aquí la
/// separación la hace la alineación y el peso, no solo el texto.
/// Explicit label and value, no parsing of punctuation in the value.
TextSpan vetLabelSpan(String label, String value) => TextSpan(children: [
  TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
  TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w400)),
]);

class VetDataRow extends StatelessWidget {
  const VetDataRow({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.valueColor,
    this.emphasized = false,
    this.compactValue = false,
  });
  final String label;
  final String value;

  /// Ícono opcional delante de la etiqueta.
  final IconData? icon;

  /// Tono del valor, si el semántico importa (por ejemplo un stock en rojo).
  final Color? valueColor;

  /// El valor es la cifra importante: se pinta más grande.
  final bool emphasized;

  /// Compact alert counters use intrinsic width, with breathing room at the end.
  final bool compactValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final muted = theme.colorScheme.onSurfaceVariant;
    final valueStyle =
        (emphasized
                ? (compactValue ? textTheme.titleMedium : textTheme.titleLarge)
                : textTheme.bodyMedium)
            ?.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor ?? theme.colorScheme.onSurface,
            );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: muted),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              label,
              style: textTheme.bodyMedium?.copyWith(color: muted, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
          // El valor comparte el ancho para poder partirse en vez de desbordar;
          // el texto se alinea a la derecha, así las cifras quedan en el borde.
          if (compactValue)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(value, style: valueStyle),
            )
          else
            Expanded(
              child: Text(value, textAlign: TextAlign.right, style: valueStyle),
            ),
        ],
      ),
    );
  }
}

/// Nota: aclaración o aviso que no es un dato.
///
/// Nivel 2. Va en letra chica y gris, separada del dato, con un ícono de
/// información opcional. [divider] dibuja un separador fino por encima para
/// despegarla de las filas de dato.
class VetNote extends StatelessWidget {
  const VetNote({
    super.key,
    required this.text,
    this.icon = VetIcons.info,
    this.divider = false,
    this.color,
  });
  final String text;
  final IconData? icon;
  final bool divider;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = color ?? theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (divider) ...[
          const SizedBox(height: 6),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          const SizedBox(height: 8),
        ] else
          const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: muted),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Estado vacío: centrado, chico y gris, con un link opcional debajo.
///
/// «No hay dosis futuras…» es una nota, no un dato. Si hay
/// algo que el usuario pueda hacer, se añade [action].
class VetEmptyState extends StatelessWidget {
  const VetEmptyState({
    super.key,
    required this.text,
    this.icon,
    this.actionLabel,
    this.onAction,
  });
  final String text;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: muted.withValues(alpha: .8)),
            const SizedBox(height: 6),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            // 12 px es el suelo legible del proyecto; el peso visual baja
            // por el tono y el icono, no por debajo de la escala.
            style: theme.textTheme.bodySmall?.copyWith(
              color: muted.withValues(alpha: .85),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 4),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Caja de aviso destacada, para lo que no debe perderse entre el resto.
///
/// La advertencia «Ningún dato leído se considera una dosis verificada» y el
/// «guardado MANUAL» del respaldo van aquí: fondo tintado, ícono y el texto en
/// su propio bloque, en vez de un párrafo más de la lista.
class VetCallout extends StatelessWidget {
  const VetCallout({
    super.key,
    required this.text,
    this.icon = VetIcons.alertOctagon,
    this.kind = VetBadgeKind.warning,
  });
  final String text;
  final IconData icon;
  final VetBadgeKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _badgeColor(theme, kind);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: .28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip seleccionable con borde, para opciones que hoy parecían texto apagado
/// (por ejemplo «Tabla CSV / PDF / XLSX»).
class VetChip extends StatelessWidget {
  const VetChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return glowChip(
      ChoiceChip(
        label: Text(label),
        avatar: icon == null ? null : Icon(icon, size: 18),
        selected: selected,
        onSelected: onSelected == null ? null : (_) => onSelected!(),
        showCheckmark: false,
        side: BorderSide(
          color: selected ? accent : theme.colorScheme.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: selected ? accent : theme.colorScheme.onSurfaceVariant,
        ),
        selectedColor: accent.withValues(alpha: .12),
        backgroundColor: theme.colorScheme.surface,
      ),
    );
  }
}

/// Tarjeta de plan: nombre y precio como encabezado, filas de dato y notas.
///
/// La etiqueta «Tu plan» marca el activo. Reúne lo que antes eran líneas
/// sueltas de texto del mismo peso.
class VetPlanCard extends StatelessWidget {
  const VetPlanCard({
    super.key,
    required this.name,
    required this.price,
    this.current = false,
    this.rows = const [],
    this.note,
    this.footer,
  });
  final String name;
  final String price;
  final bool current;
  final List<VetDataRow> rows;
  final String? note;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return VetCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(name, style: theme.textTheme.titleMedium)),
              if (current) ...[
                const SizedBox(width: 8),
                VetStatusBadge(label: 'Tu plan', kind: VetBadgeKind.success),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(price, style: theme.textTheme.titleLarge),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 6),
            ...rows,
          ],
          if (note != null) VetNote(text: note!),
          if (footer != null) ...[
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: footer),
          ],
        ],
      ),
    );
  }
}

Color _badgeColor(ThemeData theme, VetBadgeKind kind) => switch (kind) {
  VetBadgeKind.information => theme.colorScheme.primary,
  VetBadgeKind.success => theme.brightness == Brightness.dark
      ? VetColors.darkSuccess
      : VetColors.success,
  VetBadgeKind.warning => VetColors.warning,
  VetBadgeKind.danger => theme.colorScheme.error,
  VetBadgeKind.unverified => theme.colorScheme.onSurfaceVariant,
};

/// Botón secundario estilizado con borde sutil y estado de carga opcional.
class VetSecondaryButton extends StatelessWidget {
  const VetSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.fullWidth = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = !loading && onPressed != null;

    return OutlinedButton(
      onPressed: enabled ? onPressed : null,
      style: OutlinedButton.styleFrom(
        minimumSize: Size(fullWidth ? double.infinity : 48, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: VetSpacing.lg,
          vertical: VetSpacing.md,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading) ...[
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
          ] else if (icon != null) ...[
            Icon(icon, size: 18),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip de acción con resplandor suave y estado de selección.
class VetActionChip extends StatelessWidget {
  const VetActionChip({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.selected = false,
    this.accentColor,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool selected;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = accentColor ?? cs.primary;
    final isActive = onPressed != null;

    return AccentGlow(
      color: color,
      enabled: selected && isActive,
      emphasis: .6,
      radius: VetSpacing.radiusMd,
      child: ActionChip(
        avatar: icon != null ? Icon(icon, size: 16, color: color) : null,
        label: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        onPressed: onPressed,
        backgroundColor: selected
            ? color.withValues(alpha: .15)
            : isActive
            ? cs.surface
            : cs.surfaceContainerLow,
        side: BorderSide(color: selected ? color : cs.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }
}

/// Tarjeta de sección con encabezado estilizado y resplandor de acento.
class VetSectionCard extends StatelessWidget {
  const VetSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.child,
    this.onTap,
    this.trailing,
    this.padding = const EdgeInsets.all(VetSpacing.lg),
    this.radius = VetSpacing.radiusXl,
  });
  final String title;
  final IconData icon;
  final Color accentColor;
  final Widget child;
  final VoidCallback? onTap;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AccentGlow(
      color: accentColor,
      radius: radius,
      emphasis: .65,
      child: VetCard(
        radius: radius,
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 18, color: accentColor),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}
