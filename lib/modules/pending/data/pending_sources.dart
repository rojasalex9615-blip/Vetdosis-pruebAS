import '../../hospital/data/hospital_draft_store.dart';
import '../../clinic_registers/clinic_register_repository.dart';
import '../../offline/data/clinical_draft_store.dart';
import '../../offline/domain/offline_models.dart';
import '../../operations/domain/operations_repository.dart';
import '../domain/pending_entry.dart';

const emergencyPendingRoute = 'Urgencias y cuidados críticos';

/// Uses scoped readers of the original stores. Never enqueues, removes, retries,
/// modifies a receipt or guesses a clinical destination from a payload.
List<PendingSource> pendingSources({
  required SyncScope scope,
  required bool Function(String) allowed,
  SyncStore? sync,
  ClinicalDraftStore? drafts,
  HospitalDraftStore? hospitalDrafts,
  OperationsRepository? operations,
  bool offline = false,
  bool clinicalAccess = false,
  bool clinicRegistersAvailable = false,
}) => [
  if (sync != null)
    PendingSource(
      'Sincronización local',
      () async => [
        for (final row in await sync.queue(scope))
          if (row.mutation.scope.userId == scope.userId &&
              row.mutation.scope.clinicId == scope.clinicId)
            PendingEntry(
              id: 'sync:${row.mutation.id}',
              source: 'Sincronización local',
              title: 'Operación pendiente',
              state: switch (row.state) {
                QueueState.pending || QueueState.retry => PendingState.queued,
                QueueState.conflict => PendingState.conflict,
                QueueState.blocked => PendingState.blocked,
              },
              detail: switch (row.state) {
                QueueState.pending =>
                  'Guardada en la cola existente. Aún no confirmada.',
                QueueState.retry =>
                  'Sin conexión. El motor existente conserva el reintento.',
                QueueState.conflict =>
                  'Cambió la versión remota. Revisa el registro de origen.',
                QueueState.blocked =>
                  'Verifica permisos y el registro de origen antes de continuar.',
              },
            ),
      ],
    ),
  if (drafts != null && clinicalAccess && allowed(emergencyPendingRoute))
    PendingSource(
      'RCP local',
      () async => [
        for (final draft in await drafts.pendingResuscitations(
          scope.userId,
          scope.clinicId,
        ))
          for (final event in (draft['events'] as List).cast<Map>())
            PendingEntry(
              id: 'rcp:${draft['patient_id']}:${draft['case_id']}:${event['operation_id']}',
              source: 'RCP local',
              title: 'Evento de RCP pendiente',
              state: event['attempted'] == true
                  ? PendingState.uncertain
                  : PendingState.local,
              detail: event['attempted'] == true
                  ? 'Se intentó enviar. Revisa el caso antes de reintentar con su misma operación.'
                  : 'Borrador cifrado en este dispositivo; aún no enviado.',
              route: emergencyPendingRoute,
              patientId: draft['patient_id'] as String,
              caseId: draft['case_id'] as String,
              episodeId: draft['episode_id'] as String?,
            ),
      ],
    ),
  if (drafts != null && clinicalAccess && clinicRegistersAvailable)
    for (final kind in ClinicRegisterKind.values)
      if (allowed(kind.title))
        PendingSource(kind.title, () async {
          final draft = await drafts.load([
            scope.userId,
            scope.clinicId,
            'clinic-register',
            kind.code,
            'pending',
          ]);
          if (draft == null) return [];
          return [
            PendingEntry(
              id: 'register:${kind.code}:${draft['operation']}',
              source: kind.title,
              title:
                  'Registro pendiente de ${kind == ClinicRegisterKind.rpbi ? 'RPBI' : 'protocolo'}',
              state: draft['attempted'] == true
                  ? PendingState.uncertain
                  : PendingState.local,
              detail:
                  'Abre el apartado para comprobar el guardado y continuar con la operación original.',
              route: kind.title,
            ),
          ];
        }),
  if (hospitalDrafts != null && clinicalAccess && allowed('Hospitalización'))
    PendingSource('Hospitalización local', () async {
      // Defense in depth: a scoped store supplied by another account is rejected.
      if (hospitalDrafts.member.userId != scope.userId ||
          hospitalDrafts.member.clinicId != scope.clinicId) {
        throw StateError('Hospital draft scope mismatch');
      }
      return [
        for (final row in await hospitalDrafts.pending())
          PendingEntry(
            id: 'hospital:${row['patient_id']}:${row['stay_id']}:${row['draft_type']}',
            source: 'Hospitalización local',
            title: switch (row['draft_type']) {
              'care-feeding' => 'Borrador de alimentación',
              'care-catheterReview' => 'Borrador de revisión de catéter',
              'care-equipmentChange' => 'Borrador de cambio de equipo',
              'discharge' => 'Borrador de alta',
              'weight' => 'Borrador de peso',
              _ => 'Borrador de cuidados hospitalarios',
            },
            state: (row['data'] as Map)['attempted'] == true
                ? PendingState.uncertain
                : (row['data'] as Map)['operation'] == null
                ? PendingState.blocked
                : PendingState.local,
            detail:
                'Borrador cifrado de esta estancia. Revisa la hoja y los datos en Hospitalización antes de enviar; abrirlo no genera una orden.',
            route: 'Hospitalización',
            patientId: row['patient_id'] as String,
            stayId: row['stay_id'] as String,
          ),
      ];
    }),
  if (operations != null && allowed('Pendientes del equipo'))
    PendingSource('Tareas del equipo', () async {
      if (offline) throw const NetworkUnavailable();
      final data = await operations.dashboard(scope.clinicId);
      // The dashboard already filters records server-side; also require its
      // section grant instead of inferring read access from write permissions.
      if (data['sections'] is! Map ||
          (data['sections'] as Map)['tasks'] != true) {
        throw StateError('Task section unavailable');
      }
      return [
        for (final row in (data['tasks'] as List? ?? []).cast<Map>())
          if (row['completed_at'] == null)
            PendingEntry(
              id: 'task:${row['id']}',
              source: 'Tareas del equipo',
              title: row['title'] as String? ?? 'Tarea pendiente',
              state: PendingState.task,
              detail: 'Pendiente en el registro del equipo.',
              route: 'Pendientes del equipo',
            ),
      ];
    }),
];
