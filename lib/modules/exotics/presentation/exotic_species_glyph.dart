import 'package:flutter/material.dart';

import '../../../core/widgets/contrast.dart';
import '../../../vet_ui/vet_theme.dart';

/// Original vector silhouettes for the six small-mammal reference species.
/// Decorative only: the adjacent species label remains the source of identity.
enum ExoticSpeciesGlyphKind {
  mouse, rat, hamster, gerbil, guineaPig, chinchilla;

  static ExoticSpeciesGlyphKind? forName(String name) {
    final key = name.toLowerCase().trim().split(' ').firstOrNull;
    return switch (key) {
      'ratón' || 'raton' => mouse,
      'rata' => rat,
      'hámster' || 'hamster' => hamster,
      'jerbo' => gerbil,
      'cuyo' || 'cobayo' || 'cobaya' => guineaPig,
      'chinchilla' => chinchilla,
      _ => null,
    };
  }

  Color get accent => switch (this) {
    mouse => VetColors.brandSky,
    rat => VetColors.violet,
    hamster => VetColors.pink,
    gerbil => VetColors.warning,
    guineaPig => VetColors.mint,
    chinchilla => VetColors.lavender,
  };
}

class ExoticSpeciesGlyph extends StatelessWidget {
  const ExoticSpeciesGlyph({super.key, required this.kind, this.size = 52, this.bare = false, this.glyphInset = .14});
  final ExoticSpeciesGlyphKind kind;
  final double size;
  final bool bare;
  final double glyphInset;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final plate = bare ? surface : Color.alphaBlend(kind.accent.withValues(alpha: .22), surface);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: bare ? BoxDecoration(
          shape: BoxShape.circle,
          gradient: MediaQuery.highContrastOf(context) ? null : RadialGradient(
            colors: [kind.accent.withValues(alpha: .16), Colors.transparent],
          ),
        ) : BoxDecoration(
          color: plate,
          borderRadius: BorderRadius.circular(size * .30),
          boxShadow: [BoxShadow(color: kind.accent.withValues(alpha: .15), blurRadius: 10)],
        ),
        child: SizedBox.square(
          dimension: size,
          child: Padding(
            padding: EdgeInsets.all(size * glyphInset),
            child: CustomPaint(
              painter: _SpeciesPainter(kind, readableOn(kind.accent, plate), plate),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeciesPainter extends CustomPainter {
  const _SpeciesPainter(this.kind, this.ink, this.plate);
  final ExoticSpeciesGlyphKind kind;
  final Color ink, plate;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 40, size.height / 40);
    final fill = Paint()..color = ink;
    final cut = Paint()..color = plate;
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void oval(double x, double y, double w, double h) =>
        canvas.drawOval(Rect.fromLTWH(x, y, w, h), fill);
    void eye(double x, double y) => canvas.drawCircle(Offset(x, y), 1.2, cut);
    void tail(Path path, {double width = 2}) {
      stroke.strokeWidth = width;
      canvas.drawPath(path, stroke);
    }
    void triangle(Offset a, Offset b, Offset c) {
      canvas.drawPath(Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy)..lineTo(c.dx, c.dy)..close(), fill);
    }
    switch (kind) {
      case ExoticSpeciesGlyphKind.mouse:
        // Small round ears, pointed muzzle and a fine, curved tail.
        tail(Path()..moveTo(26, 27)..cubicTo(34, 28, 39, 23, 35, 17));
        oval(10, 17, 21, 15);
        oval(5, 16, 13, 12);
        oval(9, 10, 8, 8);
        triangle(const Offset(5, 19), const Offset(1, 23), const Offset(6, 26));
        oval(17, 29, 8, 3);
        eye(8.5, 21);
      case ExoticSpeciesGlyphKind.rat:
        // Longer body and tapered head, small ears and a long low tail.
        tail(Path()..moveTo(29, 26)..cubicTo(38, 32, 39, 38, 29, 36)..lineTo(25, 35));
        oval(9, 15, 25, 17);
        oval(5, 17, 15, 13);
        oval(12, 12, 6, 6);
        triangle(const Offset(7, 19), const Offset(1, 25), const Offset(10, 28));
        oval(11, 29, 8, 3);
        oval(25, 29, 8, 3);
        eye(8, 23);
      case ExoticSpeciesGlyphKind.hamster:
        // Compact rounded cheeks and body, tiny ears and no long tail.
        oval(9, 10, 24, 23);
        oval(4, 15, 17, 17);
        oval(8, 9, 7, 7);
        oval(18, 8, 7, 7);
        oval(29, 25, 5, 5);
        oval(10, 30, 7, 3);
        oval(23, 30, 7, 3);
        eye(9, 21);
      case ExoticSpeciesGlyphKind.gerbil:
        // Upright haunches, elongated hind feet and a tufted tail.
        tail(Path()..moveTo(26, 25)..quadraticBezierTo(38, 19, 34, 7));
        oval(31, 4, 7, 5);
        oval(13, 14, 18, 18);
        oval(7, 11, 14, 13);
        oval(13, 6, 6, 7);
        triangle(const Offset(8, 16), const Offset(3, 20), const Offset(10, 23));
        oval(20, 29, 14, 4);
        oval(9, 23, 7, 4);
        eye(9, 16);
      case ExoticSpeciesGlyphKind.guineaPig:
        // Barrel-shaped body, blunt snout, folded ear and no visible tail.
        oval(4, 13, 33, 19);
        oval(3, 17, 14, 13);
        oval(11, 12, 7, 7);
        oval(9, 29, 8, 4);
        oval(27, 29, 7, 4);
        canvas.drawOval(Rect.fromLTWH(18, 17, 9, 10), cut);
        eye(7, 21);
      case ExoticSpeciesGlyphKind.chinchilla:
        // Large upright rounded ears, fluffy curled tail and strong hind foot.
        tail(Path()..moveTo(26, 27)..cubicTo(40, 28, 39, 12, 31, 13), width: 5);
        oval(13, 14, 17, 21);
        oval(6, 12, 17, 14);
        oval(10, 3, 8, 14);
        oval(19, 4, 8, 13);
        canvas.drawOval(Rect.fromLTWH(12, 6, 3, 7), cut);
        canvas.drawOval(Rect.fromLTWH(21, 7, 3, 6), cut);
        oval(14, 31, 17, 4);
        oval(4, 20, 6, 5);
        eye(10, 18);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SpeciesPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.ink != ink || oldDelegate.plate != plate;
}
