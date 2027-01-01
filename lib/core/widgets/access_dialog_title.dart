import 'package:flutter/material.dart';
import '../../vet_ui/vet_components.dart';

class AccessDialogTitle extends StatelessWidget {
  const AccessDialogTitle(this.label, this.icon, {super.key});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      VetIconBox(
        icon: icon,
        accent: const Color(0xff9082ee),
        size: 36,
        softGlyphGlow: true,
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
      ),
    ],
  );
}
