import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/clinic_experience.dart';
import '../domain/clinic_experience_repository.dart';
import '../../core/data/settings_repository.dart';

/// On six-field servers the visibility choices are device preferences.
/// They never grant access and are ignored once the server returns areas.
class DeviceAreas {
  DeviceAreas(String user, String clinic) : key = 'workAreas.v1.$user.$clinic';
  final String key;

  Future<ClinicExperience> apply(ClinicExperience value) async {
    final fields = (await SharedPreferences.getInstance()).getStringList(key);
    if (fields == null) return value;
    return value.copy(
      workAreas: fields.where(allWorkAreas.contains).toSet(),
      includeAdmin: fields.contains('admin'),
    );
  }

  Future<void> write(ClinicExperience value) async {
    final saved = await (await SharedPreferences.getInstance()).setStringList(
      key,
      [...value.workAreas, if (value.includeAdmin) 'admin'],
    );
    if (!saved) throw StateError('No se pudo guardar la selección local.');
  }
}

class SupabaseClinicExperienceRepository implements ClinicExperienceRepository {
  const SupabaseClinicExperienceRepository(this.client);
  final SupabaseClient client;

  @override
  Future<ClinicExperience> read(String clinicId) async {
    final user = client.auth.currentUser?.id;
    final data = await client.rpc(
      'clinic_experience_read',
      params: {'p_clinic': clinicId},
    );
    if (data is! Map) {
      throw const FormatException('Respuesta de configuración inválida.');
    }
    final value = ClinicExperience.fromServer(Map<String, dynamic>.from(data));
    if (user == null || (data['settings'] as Map).containsKey('work_areas')) {
      return value;
    }
    return DeviceAreas(user, clinicId).apply(value);
  }

  @override
  Future<ClinicExperience> save(String clinicId, ClinicExperience value) async {
    final user = client.auth.currentUser?.id;
    Future<ClinicExperience> send(Map<String, dynamic> settings) async {
      final data = await client.rpc(
        'clinic_experience_save',
        params: {
          'p_clinic': clinicId,
          'p_expected_revision': value.revision,
          'p_settings': settings,
        },
      );
      if (data is! Map) {
        throw const FormatException('Respuesta de guardado inválida.');
      }
      return ClinicExperience.fromServer(Map<String, dynamic>.from(data));
    }

    try {
      return await send(value.toJson());
    } on PostgrestException catch (e) {
      if (e.message != 'clinic_experience_invalid_settings' ||
          user == null ||
          client.auth.currentUser?.id != user) {
        rethrow;
      }
      final saved = await send(
        value.toJson()
          ..remove('work_areas')
          ..remove('include_admin'),
      );
      final local = DeviceAreas(user, clinicId);
      await local.write(value);
      return saved.copy(
        workAreas: value.workAreas,
        includeAdmin: value.includeAdmin,
      );
    }
  }
}
