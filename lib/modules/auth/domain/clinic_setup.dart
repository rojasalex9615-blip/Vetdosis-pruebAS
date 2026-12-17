import '../../clinic_experience/domain/clinic_experience_repository.dart';
import '../../forms/domain/form_repository.dart';
import 'personal_profile.dart';
import 'personal_profile_repository.dart';

typedef ClinicDetails = ({
  String clinic,
  String name,
  String city,
  String whatsapp,
  Set<String> areas,
  bool admin,
});

/// Only for the first clinic created by its owner. Never infer its ID from
/// the order of memberships (an invitation can arrive at the same time).
class ClinicSetup {
  ClinicSetup(
    this.create,
    this.profiles,
    this.forms,
    this.preferences,
    this.accountName,
  );
  final Future<String> Function(String) create;
  final PersonalProfileRepository profiles;
  final FormRepository forms;
  final ClinicExperienceRepository preferences;
  final String? Function() accountName;

  Future<List<String>> configure(
    String id,
    ClinicDetails details,
    PersonalProfile profile,
    bool Function() sameUser,
  ) async {
    final pending = <String>[];
    if (!sameUser()) return pending;
    try {
      final current = await preferences.read(id);
      if (!sameUser()) return pending;
      await preferences.save(
        id,
        current.copy(workAreas: details.areas, includeAdmin: details.admin),
      );
    } catch (_) {
      pending.add('áreas en Ajustes');
    }
    if (sameUser() && profile.displayName != details.name) {
      try {
        await profiles.save(profile.copy(displayName: details.name));
      } catch (_) {
        pending.add('nombre en Mi perfil');
      }
    }
    if (sameUser() &&
        (details.city.isNotEmpty || details.whatsapp.isNotEmpty)) {
      try {
        final brand = await forms.branding(id);
        if (!sameUser()) return pending;
        final header = [
          (brand['header'] as String?)?.trim().isNotEmpty == true
              ? brand['header']
              : details.clinic,
          if (details.city.isNotEmpty) details.city,
          if (details.whatsapp.isNotEmpty) 'WhatsApp ${details.whatsapp}',
        ].join('\n');
        await forms.saveBranding(id, {...brand, 'header': header});
      } catch (_) {
        pending.add('contacto en Membrete y contactos');
      }
    }
    return pending;
  }
}
