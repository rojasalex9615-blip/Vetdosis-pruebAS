import '../../../core/widgets/species_icons.dart';
import '../../../vet_ui/vet_components.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/contrast.dart';
import '../../../vet_ui/vet_format.dart';
import '../domain/patient_models.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';

String patientSearchText(String text) {
  var value = text.toLowerCase().trim();
  const accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u'};
  for (final entry in accents.entries) {
    value = value.replaceAll(entry.key, entry.value);
  }
  return value.replaceAll(RegExp(r'\s+'), ' ');
}

String patientEventTimestamp(BuildContext context, DateTime timestamp) {
  final date = timestamp.toLocal();
  final local = MaterialLocalizations.of(context);
  return '${VetFormat.date(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

class PatientCatalogTile extends StatelessWidget {
  const PatientCatalogTile({
    super.key,
    required this.patient,
    required this.selected,
    this.ownerName,
    this.lastWeightKg,
    this.lastWeightOn,
    this.onTap,
    this.activities = const [],
  });
  final VetPatient patient;
  final bool selected;
  final String? ownerName;

  /// Último peso y su fecha, solo si ya se cargaron para este paciente.
  final double? lastWeightKg;
  final DateTime? lastWeightOn;
  final VoidCallback? onTap;
  final List<Widget> activities;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final age = patientAgeLabel(patient.birthDate);
    final weight = lastWeightKg;
    final weightOn = lastWeightOn;
    final hasWeight = weight != null && weightOn != null;
    return VetCard(
      padding: EdgeInsets.zero,
      frosted: true,
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            selected: selected,
            selectedTileColor: theme.colorScheme.primary.withValues(alpha: .10),
            title: Text(patient.name, style: theme.textTheme.titleMedium),
            leading: _SpeciesAvatar(patient.species),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  [
                    patient.species,
                    if (patient.breed.isNotEmpty) patient.breed,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (age != null || hasWeight)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (age != null)
                          _meta(context, VetIcons.calendar, 'Edad: $age'),
                        if (hasWeight)
                          _meta(
                            context,
                            VetIcons.scale,
                            'Último peso: ${_kgLabel(weight)} · '
                            '${VetFormat.date(weightOn)}',
                          ),
                      ],
                    ),
                  ),
                if (ownerName != null && ownerName!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: _ownerMeta(context, ownerName!),
                  ),
              ],
            ),
            trailing: Icon(
              selected ? VetIcons.checkCircle : VetIcons.chevronRight,
              color: readableOn(VetColors.violet, theme.colorScheme.surface),
            ),
            onTap: onTap,
          ),
          ...activities,
        ],
      ),
    );
  }
}

Widget _meta(BuildContext context, IconData icon, String text) => Row(
  children: [
    Icon(icon, size: 16, color: readableOn(switch (icon) {
      VetIcons.scale => VetColors.brandSky,
      VetIcons.calendar || VetIcons.calendarClock => VetColors.lilac,
      _ => VetColors.mint,
    }, Theme.of(context).colorScheme.surface)),
    const SizedBox(width: 6),
    Expanded(
      child: Text(
        text,

        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  ],
);

/// Keep the existing tutor identity as its own text node. The adjacent label
/// is descriptive, and Wrap permits long names and enlarged text to reflow.
Widget _ownerMeta(BuildContext context, String ownerName) {
  final theme = Theme.of(context);
  final style = theme.textTheme.bodySmall?.copyWith(
    color: theme.colorScheme.onSurfaceVariant,
  );
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(VetIcons.userPaw, size: 16, color: readableOn(VetColors.pink, theme.colorScheme.surface)),
      const SizedBox(width: 6),
      Expanded(
        child: Wrap(
          spacing: 3,
          children: [
            Text('Tutor:', style: style),
            Text(ownerName, style: style),
          ],
        ),
      ),
    ],
  );
}

String _kgLabel(double kg) {
  final trimmed = kg.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '${trimmed.isEmpty ? '0' : trimmed} kg';
}

class PatientIdentity extends StatelessWidget {
  const PatientIdentity({
    super.key,
    required this.patient,
    this.lastWeightKg,
    this.lastWeightOn,
    this.ownerName,
  });
  final VetPatient patient;
  final double? lastWeightKg;
  final DateTime? lastWeightOn;
  /// Provided only by a caller authorized to view owners.
  final String? ownerName;
  @override
  Widget build(BuildContext context) {
    final age = patientAgeLabel(patient.birthDate);
    final weight = lastWeightKg;
    final weightOn = lastWeightOn;
    return VetCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SpeciesAvatar(patient.species),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Expediente abierto',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    Text(
                      '${patient.name} · ${patient.species}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (patient.breed.isNotEmpty) Text(patient.breed),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          _meta(context, VetIcons.paw, patient.sex),
          _meta(context, VetIcons.calendar, 'Nacimiento: ${patient.birthDate ?? 'Pendiente'}'),
          if (age != null) _meta(context, VetIcons.calendarClock, 'Edad: $age'),
          if (weight != null && weightOn != null)
            _meta(
              context, VetIcons.scale,
              'Último peso: ${_kgLabel(weight)} · ${VetFormat.date(weightOn)}',
            ),
          if (ownerName?.trim().isNotEmpty == true)
            _ownerMeta(context, ownerName!),
        ],
      ),
    );
  }
}

class _SpeciesAvatar extends StatelessWidget {
  const _SpeciesAvatar(this.species);
  final String species;
  @override
  Widget build(BuildContext context) {
    final icon =
        indicatedSpeciesIcons([species]).firstOrNull?.$2 ?? VetIcons.paw;
    final colors = Theme.of(context).colorScheme;
    final accent = icon == VetIcons.cat ? colors.tertiary : colors.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accent.withValues(alpha: .09),
        boxShadow: [
          BoxShadow(color: accent.withValues(alpha: .14), blurRadius: 14),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(icon, color: accent, size: 25),
      ),
    );
  }
}
