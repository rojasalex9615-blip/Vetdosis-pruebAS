import 'package:supabase_flutter/supabase_flutter.dart';

enum ClinicRegisterKind {
  rpbi('rpbi', 'Control de RPBI'),
  protocol('protocol', 'Protocolos de la clínica');

  const ClinicRegisterKind(this.code, this.title);
  final String code, title;
}

class ClinicRegisterPage {
  const ClinicRegisterPage(
    this.records,
    this.canWrite,
    this.canApprove,
    this.hasMore,
  );
  final List<Map<String, dynamic>> records;
  final bool canWrite, canApprove, hasMore;
}

abstract interface class ClinicRegisterRepository {
  Future<ClinicRegisterPage> list(
    String clinic,
    ClinicRegisterKind kind,
    int offset,
  );
  Future<String> append(
    String clinic,
    ClinicRegisterKind kind,
    Map<String, String> data,
    String? previous,
    String operation,
  );
}

class SupabaseClinicRegisterRepository implements ClinicRegisterRepository {
  SupabaseClinicRegisterRepository(this.client);
  final SupabaseClient client;

  @override
  Future<ClinicRegisterPage> list(
    String clinic,
    ClinicRegisterKind kind,
    int offset,
  ) async {
    final raw = Map<String, dynamic>.from(
      await client.rpc(
            'clinic_register_list',
            params: {
              'p_clinic': clinic,
              'p_kind': kind.code,
              'p_offset': offset,
            },
          )
          as Map,
    );
    if (raw['clinic_id'] != clinic ||
        raw['kind'] != kind.code ||
        raw['schema_version'] != 1) {
      throw const FormatException('Invalid clinic register context');
    }
    return ClinicRegisterPage(
      (raw['records'] as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList(),
      raw['can_write'] == true,
      raw['can_approve'] == true,
      raw['has_more'] == true,
    );
  }

  @override
  Future<String> append(
    String clinic,
    ClinicRegisterKind kind,
    Map<String, String> data,
    String? previous,
    String operation,
  ) async =>
      await client.rpc(
            'clinic_register_append',
            params: {
              'p_clinic': clinic,
              'p_kind': kind.code,
              'p_data': data,
              'p_previous': previous,
              'p_operation': operation,
            },
          )
          as String;
}
