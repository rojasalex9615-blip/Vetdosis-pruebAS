import 'modules/offline/data/clinical_draft_store.dart';
import 'modules/clinic_registers/clinic_register_repository.dart';
import 'modules/doses/data/local_dose_record_store.dart';
import 'modules/doses/data/supabase_dose_record_store.dart';
import 'modules/aviculture/domain/poultry_farm.dart';
import 'modules/aviculture/data/supabase_poultry_farm_repository.dart';
import 'modules/aviculture/domain/rearing_project_repository.dart';
import 'modules/aviculture/data/local_rearing_project_store.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'modules/laboratory/data/supabase_lab_repository.dart';
import 'modules/laboratory/domain/lab_repository.dart';
import 'modules/beta/domain/beta_repository.dart';
import 'modules/beta/data/supabase_beta_repository.dart';
import 'modules/identity/domain/identity_repository.dart';
import 'modules/identity/data/supabase_identity_repository.dart';
import 'modules/core/domain/build_channel.dart';
import 'modules/core/domain/module_access.dart';
import 'modules/clinic_experience/domain/clinic_experience_repository.dart';
import 'modules/clinic_experience/data/supabase_clinic_experience_repository.dart';
import 'modules/core/data/supabase_module_access_repository.dart';
import 'modules/support/domain/support_repository.dart';
import 'modules/support/data/supabase_support_repository.dart';
import 'modules/ai/domain/ai_repository.dart';
import 'modules/ai/data/supabase_ai_repository.dart';
import 'modules/subscriptions/domain/subscription_repository.dart';
import 'modules/subscriptions/data/supabase_subscription_repository.dart';
import 'modules/operations/domain/operations_repository.dart';
import 'modules/operations/data/supabase_operations_repository.dart';
import 'modules/personal_space/data/supabase_personal_space_repository.dart';
import 'modules/personal_space/domain/personal_space.dart';
import 'modules/attendance/domain/attendance_repository.dart';
import 'modules/attendance/data/supabase_attendance_repository.dart';
import 'modules/backup/domain/backup_repository.dart';
import 'modules/backup/data/supabase_backup_repository.dart';
import 'modules/backup/data/google_drive_backup_client.dart';
import 'modules/inventory/domain/inventory_repository.dart';
import 'modules/inventory/data/supabase_inventory_repository.dart';
import 'modules/prescribing/domain/prescribing_repository.dart';
import 'modules/prescribing/data/supabase_prescribing_repository.dart';
import 'modules/review/domain/review_catalog_repository.dart';
import 'modules/review/data/supabase_review_catalog_repository.dart';
import 'modules/production/domain/porcino_repository.dart';
import 'modules/production/domain/production_unit_repository.dart';
import 'modules/production/data/local_production_unit_store.dart';
import 'modules/production/data/supabase_porcino_repository.dart';
import 'modules/production/data/supabase_production_farm_repository.dart';
import 'modules/production/data/supabase_production_write_repository.dart';
import 'modules/exotics/data/supabase_exotic_repository.dart';
import 'modules/exotics/data/supabase_exotic_write_repository.dart';
import 'modules/exotics/domain/exotic_dashboard.dart';
import 'modules/exotics/domain/exotic_write_repository.dart';
import 'modules/production/domain/production_farm.dart';
import 'modules/production/domain/production_write_repository.dart';
import 'modules/reproduction/domain/gestation.dart';
import 'modules/reproduction/domain/gestation_write_repository.dart';
import 'modules/reproduction/data/supabase_gestation_repository.dart';
import 'modules/reproduction/data/supabase_gestation_write_repository.dart';
import 'modules/production/domain/feed_inventory.dart';
import 'modules/production/domain/feed_write_repository.dart';
import 'modules/production/data/supabase_feed_inventory_repository.dart';
import 'modules/production/data/supabase_feed_write_repository.dart';
import 'modules/aviculture/domain/aviculture_records_repository.dart';
import 'modules/aviculture/data/supabase_aviculture_records_repository.dart';
import 'modules/calculations/data/reference_library_repository.dart';
import 'modules/forms/clinical/clinical_repository.dart';
import 'modules/forms/domain/form_repository.dart';
import 'modules/auth/domain/clinic_setup.dart';
import 'modules/forms/data/supabase_form_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'modules/hospital/application/hospital_alerts.dart';
import 'modules/hospital/application/native_alarm_backend.dart';
import 'modules/hospital/application/hospital_push_service.dart';
import 'modules/hospital/data/supabase_hospital_repository.dart';
import 'modules/hospital/domain/hospital_repository.dart';
import 'modules/hospital/domain/hospital_models.dart';
import 'modules/patients/domain/patient_repository.dart';
import 'modules/patients/data/supabase_patient_repository.dart';
import 'package:flutter/material.dart';
import 'core/app.dart';
import 'core/telemetry/product_usage_qa_gate.dart';
import 'core/telemetry/product_usage_public_gate.dart';
import 'core/telemetry/product_usage_service.dart';
import 'modules/doses/data/personal_dose_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:app_links/app_links.dart';
import 'package:http/http.dart' as http;
import 'modules/auth/domain/registration_confirmation.dart';
import 'modules/auth/data/registration_confirmation_repository.dart';
import 'modules/auth/data/registration_link_cleanup.dart';
import 'modules/auth/data/supabase_auth_repository.dart';
import 'modules/auth/presentation/auth_view_model.dart';
import 'modules/core/data/settings_repository.dart';
import 'modules/core/presentation/core_view_model.dart';
import 'modules/offline/data/local_database.dart';
import 'modules/offline/data/local_store.dart';
import 'modules/offline/application/sync_engine.dart';
import 'modules/offline/application/membership_sync_authority.dart';
import 'modules/offline/domain/offline_models.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Uri? registrationUri;
  if (kIsWeb && isRegistrationConfirmationUri(Uri.base)) {
    registrationUri = Uri.base;
    clearRegistrationLink();
  } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      final initial = await AppLinks().getInitialLink()
          .timeout(const Duration(seconds: 2));
      if (initial != null && isRegistrationConfirmationUri(initial)) {
        registrationUri = initial;
      }
    } catch (_) {
      // Other links, including recovery, remain with the existing SDK.
    }
  }
  final repository = SettingsRepository();
  final settings = await repository.load();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  const channel = String.fromEnvironment('APP_CHANNEL');
  validateBuildBackend(channel, url);
  const existingSchema = bool.fromEnvironment(
    'SUPABASE_EXISTING_SCHEMA',
    defaultValue: true,
  );
  const googleEnabled = bool.fromEnvironment('SUPABASE_GOOGLE_ENABLED');
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      channel == 'beta') {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      // Never block patient care or local alarms when FCM is unavailable.
    }
  }
  HospitalPushService? pushService;
  AuthViewModel? auth;
  BetaRepository? beta;
  SyncEngine? sync;
  PersonalDoseRepository? personalDoses;
  DoseStoreFactory? doseStores;
  PatientRepository? patients;
  HospitalRepository? hospital;
  FormRepository? forms;
  IdentityRepository? identity;
  ClinicalRepository? clinical;
  LabRepository? laboratory;
  PrescribingRepository? prescribing;
  ReferenceLibraryRepository? referenceLibrary;
  InventoryRepository? inventory;
  OperationsRepository? operations;
  ClinicRegisterRepository? clinicRegisters;
  ClinicalDraftStore? clinicRegisterDrafts;
  PersonalSpaceRepository? personalSpace;
  AttendanceRepository? attendance;
  BackupRepository? backup;
  AiRepository? ai;
  SubscriptionRepository? subscriptions;
  SupportRepository? support;
  ModuleAccessRepository? moduleAccess;
  ClinicExperienceRepository? experienceRepository;
  ReviewCatalogRepository? reviewCatalog;
  PorcinoRepository? porcino;
  ProductionFarmRepository? farm;
  ProductionWriteRepository? farmWrite;
  GestationRepository? gestation;
  GestationWriteRepository? gestationWrite;
  FeedInventoryRepository? feed;
  FeedWriteRepository? feedWrite;
  ExoticDashboardRepository? exotics;
  ExoticWriteRepository? exoticsWrite;
  ProductionUnitRepository? productionUnits;
  RearingProjectRepository? rearingProjects;
  PoultryFarmRepository? poultryFarms;
  AvicultureRecordsRepository? aviculture;
  if (url.isNotEmpty && key.isNotEmpty) {
    const build = int.fromEnvironment('BETA_BUILD');
    await Supabase.initialize(
      url: url,
      publishableKey: key,
      headers: channel == 'beta' ? {'x-vetdosis-build': '$build'} : null,
    );
    if (channel == 'beta') {
      beta = SupabaseBetaRepository(Supabase.instance.client, build);
    }
    personalDoses = SupabasePersonalDoseRepository(Supabase.instance.client);
    doseStores = (clinic) =>
        SupabaseDoseRecordStore(Supabase.instance.client, clinicId: clinic);
    patients = SupabasePatientRepository(Supabase.instance.client);
    hospital = SupabaseHospitalRepository(Supabase.instance.client);
    forms = SupabaseFormRepository(Supabase.instance.client);
    identity = SupabaseIdentityRepository(Supabase.instance.client);
    clinical = SupabaseClinicalRepository(Supabase.instance.client);
    laboratory = SupabaseLabRepository(Supabase.instance.client);
    prescribing = SupabasePrescribingRepository(Supabase.instance.client);
    referenceLibrary = SupabaseReferenceLibraryRepository(
      Supabase.instance.client,
    );
    inventory = SupabaseInventoryRepository(Supabase.instance.client);
    operations = SupabaseOperationsRepository(Supabase.instance.client);
    clinicRegisters = SupabaseClinicRegisterRepository(Supabase.instance.client);
    personalSpace = SupabasePersonalSpaceRepository(Supabase.instance.client);
    attendance = SupabaseAttendanceRepository(Supabase.instance.client);
    backup = SupabaseBackupRepository(Supabase.instance.client);
    ai = SupabaseAiRepository(Supabase.instance.client);
    support = SupabaseSupportRepository(Supabase.instance.client);
    subscriptions = SupabaseSubscriptionRepository(Supabase.instance.client);
    moduleAccess = SupabaseModuleAccessRepository(Supabase.instance.client);
    experienceRepository = SupabaseClinicExperienceRepository(
      Supabase.instance.client,
    );
    reviewCatalog = SupabaseReviewCatalogRepository(Supabase.instance.client);
    porcino = SupabasePorcinoRepository(Supabase.instance.client);
    farm = SupabaseProductionFarmRepository(Supabase.instance.client);
    farmWrite = SupabaseProductionWriteRepository(Supabase.instance.client);
    gestation = SupabaseGestationRepository(Supabase.instance.client);
    gestationWrite = SupabaseGestationWriteRepository(Supabase.instance.client);
    feed = SupabaseFeedInventoryRepository(Supabase.instance.client);
    feedWrite = SupabaseFeedWriteRepository(Supabase.instance.client);
    exotics = SupabaseExoticRepository(Supabase.instance.client);
    exoticsWrite = SupabaseExoticWriteRepository(Supabase.instance.client);
    aviculture = SupabaseAvicultureRecordsRepository(Supabase.instance.client);
    poultryFarms = SupabasePoultryFarmRepository(Supabase.instance.client);
    final localStore = LocalStore(await openOfflineDatabase());
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      clinicRegisterDrafts = ClinicalDraftStore(localStore.database);
    }
    // Las unidades de produccion viven en la misma base local que el resto del
    // modo sin conexion: no hace falta otro archivo para ellas.
    productionUnits = LocalProductionUnitStore(localStore.database);
    rearingProjects = LocalRearingProjectStore(localStore.database);
    final authRepository = SupabaseAuthRepository(
      Supabase.instance.client,
      existingSchema: existingSchema,
    );
    // Domain adapters are registered when their versioned backend is implemented.
    sync = SyncEngine(
      localStore,
      MembershipSyncAuthority(authRepository, localStore),
      const [],
    );
    auth = AuthViewModel(
      authRepository,
      clinicSetup: ClinicSetup(
        authRepository.createClinicWithId,
        authRepository,
        forms,
        experienceRepository,
        () => authRepository.accountName,
      ),
      googleEnabled: googleEnabled,
      cache: localStore,
      syncStore: localStore,
      refreshInterval: const Duration(seconds: 30),
      onVerifiedAccess: (members) async {
        for (final member in members) {
          await sync!.synchronize(SyncScope(member.userId, member.clinicId));
        }
      },
      onBeforeSignOut: (userId) async =>
          await pushService?.beforeSignOut(userId),
    );
    await auth.start();
  }
  final core = CoreViewModel(repository, settings, syncEngine: sync);
  final backend = NativeAlarmBackend(
    onOpen: () => core.navigate('Hospitalización'),
  );
  final alerts = HospitalAlerts(backend, await SharedPreferences.getInstance());
  await alerts.initialize();
  if (auth != null &&
      Firebase.apps.isNotEmpty &&
      channel == 'beta' &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android) {
    final service = HospitalPushService(
      Supabase.instance.client,
      FirebaseMessaging.instance,
      await SharedPreferences.getInstance(),
      backend.plugin,
      () => core.navigate('Hospitalización'),
    );
    try {
      await service.initialize();
      pushService = service;
    } catch (_) {
      await service.dispose();
    }
  }
  Future<void> bindAlerts() async {
    final member = auth?.active;
    final scope = member != null && HospitalAccess(member.role).clinical
        ? '${member.userId}:${member.clinicId}:${member.role.name}'
        : null;
    try {
      await alerts.bind(scope);
    } catch (_) {
      alerts.reportFailure(
        'No se pudieron cancelar los avisos anteriores. Revisa los ajustes de notificaciones.',
      );
    }
  }

  await bindAlerts();
  auth?.addListener(bindAlerts);
  if (pushService != null) {
    await pushService.bind(auth?.active);
    auth?.addListener(() => unawaited(pushService!.bind(auth?.active)));
  }
  final usageQaPlatform = connectedUsageQaPlatform(
    enabled: const bool.fromEnvironment('VETDOSIS_USAGE_CONNECTED_QA'),
    channel: channel,
    backend: url,
    web: kIsWeb,
    browserUri: Uri.base,
    nativePlatform: defaultTargetPlatform,
  );
  final usagePublicPlatform = connectedUsagePublicPlatform(
    enabled: const bool.fromEnvironment('VETDOSIS_USAGE_PUBLIC_WEB'),
    channel: channel,
    backend: url,
    web: kIsWeb,
    browserUri: Uri.base,
  );
  final usagePlatform = usagePublicPlatform ?? usageQaPlatform;
  runApp(
    VetDosisApp(
      usageFactory: usagePlatform != null && key.isNotEmpty
          ? () => ProductUsageService.supabase(
                Supabase.instance.client, usagePlatform,
                publicNoticeOnly: usagePublicPlatform != null,
                featureQaEnabled: usageQaPlatform != null &&
                    usagePublicPlatform == null &&
                    const bool.fromEnvironment('VETDOSIS_USAGE_FEATURES_QA'),
              )
          : null,
      model: core,
      auth: auth,
      beta: beta,
      personalDoses: personalDoses,
      doseStores: doseStores,
      patients: patients,
      hospital: hospital,
      hospitalPushService: pushService,
      forms: forms,
      identity: identity,
      clinical: clinical,
      laboratory: laboratory,
      prescribing: prescribing,
      referenceLibrary: referenceLibrary,
      inventory: inventory,
      operations: operations,
      clinicRegisters: clinicRegisters,
      clinicRegisterDrafts: clinicRegisterDrafts,
      personalSpace: personalSpace,
      attendance: attendance,
      backup: backup,
      googleDriveBackup: GoogleDriveBackupClient(),
      ai: ai,
      subscriptions: subscriptions,
      support: support,
      moduleAccess: moduleAccess,
      experienceRepository: experienceRepository,
      reviewCatalog: reviewCatalog,
      porcino: porcino,
      farm: farm,
      farmWrite: farmWrite,
      gestation: gestation,
      gestationWrite: gestationWrite,
      feed: feed,
      feedWrite: feedWrite,
      exotics: exotics,
      exoticsWrite: exoticsWrite,
      aviculture: aviculture,
      units: productionUnits,
      rearingProjects: rearingProjects,
      poultryFarms: poultryFarms,
      hospitalAlerts: alerts,
      requireAuth: true,
      initialRegistrationLink: RegistrationInitialLink(registrationUri),
      registrationVerifier: channel == 'beta' && url.isNotEmpty && key.isNotEmpty
          ? (tokenHash) async {
              final client = http.Client();
              try {
                return await RegistrationConfirmationRepository(
                  Uri.parse(url), key, client,
                ).verify(tokenHash);
              } finally {
                client.close();
              }
            }
          : null,
    ),
  );
}
