import 'package:flutter/material.dart';
import '../../vet_ui/vet_icons.dart';

/// Presentation only: retains source species labels and never broadens a pauta.
List<(String, IconData)> indicatedSpeciesIcons(Iterable<String> species) {
  final labels = <String, IconData>{};
  final patterns = <(String, String, IconData)>[
    ('Perro', r'perros?|caninos?|canine|dogs?', VetIcons.dog),
    ('Gato', r'gatos?|felinos?|feline|cats?', VetIcons.cat),
    ('Bovino', r'bovinos?|bovinas?|vacunos?|bovine|cattle', VetIcons.cow),
    ('Equino', r'equinos?|caballos?|equine|horses?', VetIcons.horse),
    ('Porcino', r'porcinos?|cerdos?|porcine|swine|pigs?', VetIcons.pig),
    (
      'Ovino / caprino',
      r'ovinos?|caprinos?|ovejas?|cabras?|sheep|goats?',
      VetIcons.sheep,
    ),
    ('Ave', r'aves?|aviar|avian|birds?|gallinas?', VetIcons.bird),
    ('Pez', r'peces|pez|fish|tilapia|trucha', VetIcons.fish),
    ('Conejo', r'conejos?|rabbits?', VetIcons.rabbit),
    ('Reptil', r'reptiles?|reptil|reptile|lagartos?', VetIcons.lizard),
    ('Tortuga', r'tortugas?|turtles?', VetIcons.turtle),
    ('Serpiente', r'serpientes?|snakes?', VetIcons.snake),
  ];
  for (final raw in species) {
    final text = raw.toLowerCase();
    var recognized = false;
    for (final item in patterns) {
      if (RegExp('\\b(?:${item.$2})\\b', unicode: true).hasMatch(text)) {
        labels[item.$1] = item.$3;
        recognized = true;
      }
    }
    if (!recognized && raw.trim().isNotEmpty) labels[raw.trim()] = VetIcons.paw;
  }
  return [for (final item in labels.entries) (item.key, item.value)];
}

class SpeciesIcons extends StatelessWidget {
  const SpeciesIcons({super.key, required this.species, this.size = 18});
  final Iterable<String> species;
  final double size;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final item in indicatedSpeciesIcons(species))
        Tooltip(
          message: 'Especie indicada: ${item.$1}',
          child: Semantics(
            label: 'Especie indicada: ${item.$1}',
            child: Icon(
              item.$2,
              size: size,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
    ],
  );
}
