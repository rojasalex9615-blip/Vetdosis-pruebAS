import 'dart:async';
import 'telemetry/product_usage_service.dart';
import 'telemetry/product_usage_consent_panel.dart';
import 'telemetry/product_usage_route_presence.dart';
import '../modules/ai/domain/local_action.dart';
import '../modules/ai/presentation/local_tools.dart';
import '../modules/ai/presentation/patient_intake.dart';
import '../modules/ai/presentation/assistant_host.dart';
import '../modules/hospital/data/hospital_draft_store.dart';
import '../modules/pending/data/pending_access.dart';
import '../modules/pending/data/pending_sources.dart';
import '../modules/pending/presentation/pending_center_screen.dart';
import '../modules/offline/domain/offline_models.dart' show SyncScope;
import '../modules/offline/data/clinical_draft_store.dart';
import '../modules/clinic_registers/clinic_register_repository.dart';
import '../modules/clinic_registers/clinic_register_screen.dart';
import '../modules/emergency/presentation/resuscitation_recovery_screen.dart';
import '../modules/anesthesia/presentation/geriatric_anesthesia_review.dart';
import '../vet_ui/vet_format.dart';
import '../modules/doses/presentation/farmacologico_dose_screen.dart';
import '../modules/doses/presentation/rapid_documented_dose_screen.dart';
import '../modules/doses/presentation/calculation_quick_actions.dart';
import '../modules/doses/presentation/commercial_package_dose_screen.dart';
import '../modules/doses/presentation/dose_input_review_screen.dart';
import '../modules/doses/domain/dose_math_seed.dart';
import '../modules/doses/data/local_dose_record_store.dart';
import '../modules/doses/presentation/patient_dose_calculations_screen.dart';
import 'widgets/app_heading_scope.dart';
import '../modules/aviculture/domain/poultry_farm.dart';
import '../modules/aviculture/domain/rearing_project_repository.dart';
import '../modules/hospital/presentation/hospital_calculation_access.dart';
import '../modules/about/presentation/app_info_screen.dart';
import 'widgets/accent_glow.dart';
import 'widgets/work_area_tile.dart';
import 'widgets/brand_gradient.dart';
import 'widgets/action_pastels.dart';
import 'widgets/glass_surface.dart';
import 'widgets/radial_shortcuts.dart';
import 'widgets/interface_motion.dart';
import 'widgets/paw_refresh.dart';
import 'widgets/screen_title.dart';
import '../modules/hospital/presentation/hospital_dose_patient_screen.dart';
import '../modules/clinic_experience/domain/clinic_experience.dart';
import '../modules/clinic_experience/domain/clinic_experience_repository.dart';
import '../modules/clinic_experience/presentation/clinic_experience_boundary.dart';
import '../modules/clinic_experience/presentation/clinic_experience_screen.dart';
import '../modules/auth/presentation/team_duty_screen.dart';
import '../modules/notifications/data/inbox_source.dart';
import '../modules/notifications/presentation/notification_bell_menu.dart';
import '../modules/review/domain/review_catalog_repository.dart';
import '../modules/review/presentation/review_catalog_screen.dart';
import '../modules/auth/domain/auth_repository.dart';

import 'dart:math' as math;

import 'widgets/app_version_label.dart';
import '../modules/finance/presentation/financial_planning_panel.dart';
import '../modules/operations/presentation/productivity_screen.dart';
import '../modules/core/presentation/section_menu.dart';
import '../modules/exotics/domain/exotic_dashboard.dart';
import '../modules/exotics/domain/exotic_write_repository.dart';
import '../modules/exotics/presentation/exotics_menu.dart';
import '../modules/production/presentation/production_menu.dart';
import '../modules/production/domain/porcino_repository.dart';
import '../modules/production/domain/production_farm.dart';
import '../modules/production/domain/production_unit_repository.dart';
import '../modules/production/domain/production_write_repository.dart';
import '../modules/reproduction/domain/gestation.dart';
import '../modules/reproduction/domain/gestation_write_repository.dart';
import '../modules/production/domain/feed_inventory.dart';
import '../modules/production/domain/feed_write_repository.dart';
import '../modules/dashboard/presentation/home_pilot.dart';
import '../vet_ui/vet_theme.dart';
import '../vet_ui/vet_components.dart';
import 'widgets/neu_identity.dart';
import 'widgets/brand_mark.dart';
import '../modules/beta/domain/beta_repository.dart';
import '../modules/beta/presentation/beta_boundary.dart';
import '../modules/identity/domain/identity_repository.dart';
import '../modules/identity/presentation/identity_panel.dart';
import '../modules/identity/presentation/active_professional.dart';
import '../modules/dashboard/presentation/alert_preferences_panel.dart';
import 'widgets/workspace_panel.dart';
import 'widgets/neu_controls.dart';
import '../modules/dashboard/presentation/dashboard_screen.dart';
import '../modules/dashboard/presentation/dashboard_preferences_screen.dart';
import '../modules/dashboard/presentation/dashboard_view_model.dart';
import '../modules/core/domain/navigation_access.dart';
import '../modules/core/domain/module_access.dart';
import '../modules/core/presentation/module_access_boundary.dart';
import '../modules/inventory/presentation/quick_scan_screen.dart';
import '../modules/support/domain/support_repository.dart';
import '../modules/support/presentation/support_screen.dart';
import '../modules/welcome/presentation/product_screen.dart';
import '../modules/laboratory/domain/lab_repository.dart';
import '../modules/laboratory/presentation/lab_screen.dart';
import '../modules/welcome/presentation/public_welcome_screen.dart';
import 'localization/ui_copy.dart';
import '../modules/welcome/presentation/guided_start_screen.dart';
import '../modules/ai/domain/ai_repository.dart';
import '../modules/ai/presentation/ai_screen.dart';
import '../modules/ai/presentation/starter_help_panel.dart';
import '../modules/subscriptions/domain/subscription_repository.dart';
import '../modules/subscriptions/presentation/subscription_screen.dart';
import '../modules/operations/domain/operations_repository.dart';
import '../modules/personal_space/domain/personal_space.dart';
import '../modules/personal_space/presentation/personal_space_screen.dart';
import '../modules/operations/presentation/operations_screen.dart';
import '../modules/operations/presentation/contact_directory_screen.dart';
import '../modules/operations/presentation/promotions_screen.dart';
import '../modules/operations/presentation/commission_panel.dart';
import '../modules/attendance/domain/attendance_repository.dart';
import '../modules/attendance/presentation/attendance_screen.dart';
import '../modules/backup/domain/backup_repository.dart';
import '../modules/backup/domain/drive_backup_client.dart' as drive_auth;
import '../modules/backup/presentation/backup_screen.dart';
import '../modules/inventory/domain/inventory_repository.dart';
import '../modules/inventory/presentation/inventory_screen.dart';
import '../modules/calculations/presentation/calculation_screen.dart';
import '../modules/calculations/data/reference_library_repository.dart';
import '../modules/prescribing/domain/prescribing_repository.dart';
import '../modules/prescribing/presentation/prescribing_screen.dart';
import '../modules/forms/clinical/clinical_repository.dart';
import '../modules/forms/clinical/clinical_screen.dart';
import '../modules/forms/domain/form_repository.dart';
import '../modules/forms/presentation/forms_screen.dart';
import '../modules/hospital/domain/hospital_repository.dart';
import '../modules/hospital/domain/hospital_history.dart';
import '../modules/hospital/application/hospital_alerts.dart';
import '../modules/hospital/application/hospital_push_service.dart';
import '../modules/hospital/presentation/hospital_screen.dart';
import '../modules/aviculture/domain/aviculture_records_repository.dart';
import '../modules/patients/domain/patient_repository.dart';
import '../modules/patients/domain/patient_models.dart';
import '../modules/patients/domain/registry_dose_weight.dart';
import '../modules/doses/presentation/registry_dose_weight_picker.dart';
import '../modules/patients/domain/recorded_weight.dart';
import '../modules/patients/presentation/patients_screen.dart';

import 'package:flutter/material.dart';

import '../modules/doses/presentation/dose_screen.dart';
import '../modules/doses/presentation/dose_label_scanner_screen.dart';
import '../modules/doses/presentation/vademecum_screen.dart';
import '../modules/doses/data/catalog_repository.dart';
import '../modules/doses/presentation/dose_math_tools.dart';
import '../modules/doses/presentation/dose_math_menu.dart';
import '../modules/doses/data/personal_dose_repository.dart';
import '../modules/auth/domain/clinic_membership.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import '../modules/core/presentation/core_view_model.dart';
import '../modules/auth/presentation/auth_view_model.dart';
import '../modules/auth/presentation/auth_screen.dart';
import '../modules/auth/domain/registration_confirmation.dart';
import '../modules/auth/presentation/registration_confirmation_screen.dart';
import '../modules/auth/domain/personal_profile_repository.dart';
import '../modules/auth/presentation/birthday_banner.dart';
import '../vet_ui/vet_icons.dart';
import '../modules/search/data/clinic_search_source.dart';
import '../modules/search/domain/universal_search.dart';
import '../modules/search/presentation/universal_search_screen.dart';

/// Linea de un control de seleccion en estilo neumorfico.
///
/// Solo hay linea cuando el control esta elegido —o mientras se pulsa o
/// tiene el foco, que es cuando conviene senalarlo—, y es la del primario.
/// En reposo no lleva ninguna: lo que lo separa del fondo es el relieve.
BorderSide? Function(Set<WidgetState>) _neuSide(Color primary) =>
    (states) => states.contains(WidgetState.disabled)
        ? BorderSide.none
        : states.contains(WidgetState.selected) ||
              states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.focused)
        ? BorderSide(color: primary, width: 1.5)
        : BorderSide.none;

/// Relieve del control: levantado en reposo, hundido al pulsar, plano si
/// esta deshabilitado, que es como se comporta una tecla de verdad.
double _neuElevation(Set<WidgetState> states) =>
    states.contains(WidgetState.disabled)
    ? 0
    : states.contains(WidgetState.pressed)
    ? 1
    : 2;

/// Sombra del relieve, en el mismo tono que usan las tarjetas.
Color _neuShadow(bool dark) =>
    dark ? const Color(0x33000000) : const Color(0x47B8BDCE);

/// Los cinco temas del selector de Ajustes, con nombre y semilla.
///
/// El indice 0 es el verdeazulado, el tema por omision.
///
/// Conviene saber que esto revierte lo VISIBLE de 54bddae, que habia pasado
/// el primario de verde a morado y esta fusionado en main. No se revierte el
/// commit: el morado no se pierde, baja a ser el segundo tono y se puede
/// elegir en Ajustes. Lo que cambia es cual sale sin tocar nada.
///
/// Los otros cuatro eran colores de catalogo (oceano, indigo, ambar,
/// obsidiana) ajenos a la familia, asi que al elegir uno la app dejaba de
/// parecerse a si misma; pasan a [VetColors].
///
/// Son SEMILLAS, no colores finales. Material 3 deriva de cada una un
/// `primary` y un `onPrimary` que contrastan entre si, que es lo que exige
/// `platform_review_test` a las cinco paletas en los dos brillos. Por eso ya
/// no hace falta elegir a mano un morado claro para oscuro y otro para claro.
const paletteNames = ['Turquesa', 'Amatista', 'Cielo', 'Lila', 'Menta'];
const paletteColors = [
  Color(0xFF087F83),
  VetColors.purple,
  VetColors.brandSky,
  VetColors.brandLilac,
  VetColors.mint,
];

/// Mantiene el Navigator estable, pero elimina las rutas privadas cuando
/// cambia la identidad o el contexto de seguridad de la sesión.
class SessionRouteGuard extends StatefulWidget {
  const SessionRouteGuard({
    super.key,
    required this.auth,
    required this.builder,
    this.usageFactory,
  });

  final ProductUsageService Function()? usageFactory;
  final AuthViewModel? auth;
  final Widget Function(
    BuildContext context,
    GlobalKey<NavigatorState> navigatorKey,
  )
  builder;

  @override
  State<SessionRouteGuard> createState() => _SessionRouteGuardState();
}

class _SessionRouteGuardState extends State<SessionRouteGuard>
    with WidgetsBindingObserver {
  ProductUsageService? _usage;
  String? _usageOwner;

  void _syncUsage() {
    final auth = widget.auth;
    final owner = auth?.signedIn == true && auth?.recoveringPassword != true
        ? auth?.repository.userId : null;
    if (owner == _usageOwner && _usage != null) return;
    _usage?.dispose();
    _usage = null;
    _usageOwner = owner;
    if (owner == null) return;
    final service = widget.usageFactory?.call();
    _usage = service;
    if (service != null) unawaited(_recordOpen(service));
  }

  Future<void> _recordOpen(ProductUsageService service) async {
    if (await service.refresh() && mounted && identical(_usage, service)) {
      await service.foreground();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final service = _usage;
      if (service != null) unawaited(_recordOpen(service));
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _usage?.background();
    }
  }

  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  String? _sessionFingerprint;

  String _fingerprint(AuthViewModel? auth) {
    if (auth == null) return 'no-auth';
    final member = auth.active;
    // `offline` no entra: un parpadeo de red lo cambia y no es un cambio de
    // sesion. Incluirlo hacia que `popUntil` devolviera al inicio a media
    // consulta cada vez que se perdia la conexion un momento.
    return [
      auth.repository.userId ?? 'signed-out',
      auth.signedIn,
      auth.recoveringPassword,
      member?.userId ?? '',
      member?.clinicId ?? '',
      member?.role.name ?? '',
    ].join('|');
  }

  @override
  void initState() {
    super.initState();
    _sessionFingerprint = _fingerprint(widget.auth);
    widget.auth?.addListener(_handleSessionChange);
    WidgetsBinding.instance.addObserver(this);
    _syncUsage();
  }

  @override
  void didUpdateWidget(covariant SessionRouteGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.auth != widget.auth) {
      oldWidget.auth?.removeListener(_handleSessionChange);
      _sessionFingerprint = _fingerprint(widget.auth);
      widget.auth?.addListener(_handleSessionChange);
    }
    if (oldWidget.usageFactory != widget.usageFactory) {
      _usage?.dispose();
      _usage = null;
    }
    _syncUsage();
  }

  void _handleSessionChange() {
    final previous = _usage;
    _syncUsage();
    if (!identical(previous, _usage) && mounted) setState(() {});
    final next = _fingerprint(widget.auth);
    if (next == _sessionFingerprint) return;
    _sessionFingerprint = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    });
  }

  @override
  void dispose() {
    widget.auth?.removeListener(_handleSessionChange);
    WidgetsBinding.instance.removeObserver(this);
    _usage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductUsageScope(
    service: _usage,
    child: widget.builder(context, _navigatorKey),
  );
}

/// Raiz de la aplicacion: arma el tema, decide si hay que autenticar y
/// entrega los repositorios que cada modulo necesita.
class VetDosisApp extends StatelessWidget {
  const VetDosisApp({
    super.key,
    required this.model,
    this.auth,
    this.requireAuth = false,
    this.initialRegistrationLink,
    this.registrationVerifier,
    this.usageFactory,
    this.beta,
    this.personalDoses,
    this.doseStores,
    this.patients,
    this.hospital,
    this.hospitalAlerts,
    this.hospitalPushService,
    this.forms,
    this.identity,
    this.clinical,
    this.prescribing,
    this.referenceLibrary,
    this.inventory,
    this.operations,
    this.clinicRegisters,
    this.clinicRegisterDrafts,
    this.personalSpace,
    this.attendance,
    this.backup,
    this.googleDriveBackup,
    this.ai,
    this.subscriptions,
    this.support,
    this.moduleAccess,
    this.experienceRepository,
    this.reviewCatalog,
    this.porcino,
    this.farm,
    this.farmWrite,
    this.gestation,
    this.gestationWrite,
    this.feed,
    this.feedWrite,
    this.exotics,
    this.exoticsWrite,
    this.units,
    this.rearingProjects,
    this.poultryFarms,
    this.aviculture,
    this.inboxSeenStore,
    this.laboratory,
  });
  final CoreViewModel model;
  final AuthViewModel? auth;
  final bool requireAuth;
  final RegistrationInitialLink? initialRegistrationLink;
  final RegistrationVerifier? registrationVerifier;
  // No real factory in main.dart until privacy review and deployment approval.
  final ProductUsageService Function()? usageFactory;
  final BetaRepository? beta;
  final PersonalDoseRepository? personalDoses;
  final DoseStoreFactory? doseStores;
  final PatientRepository? patients;
  final HospitalRepository? hospital;
  final HospitalAlerts? hospitalAlerts;
  final HospitalPushService? hospitalPushService;
  final FormRepository? forms;
  final IdentityRepository? identity;
  final ClinicalRepository? clinical;
  final PrescribingRepository? prescribing;
  final ReferenceLibraryRepository? referenceLibrary;
  final InventoryRepository? inventory;
  final OperationsRepository? operations;
  final ClinicRegisterRepository? clinicRegisters;
  final ClinicalDraftStore? clinicRegisterDrafts;
  final PersonalSpaceRepository? personalSpace;
  final AttendanceRepository? attendance;
  final BackupRepository? backup;
  final drive_auth.DriveBackupClient? googleDriveBackup;
  final AiRepository? ai;
  final SubscriptionRepository? subscriptions;
  final SupportRepository? support;
  final ModuleAccessRepository? moduleAccess;
  final ClinicExperienceRepository? experienceRepository;
  final ReviewCatalogRepository? reviewCatalog;
  final PorcinoRepository? porcino;

  /// Los lotes, eventos y registros reales de la granja.
  final ProductionFarmRepository? farm;

  /// Por donde el Dashboard Pecuario guarda lotes, registros y eventos.
  final ProductionWriteRepository? farmWrite;

  /// Gestaciones. Son compartidas: las usan produccion y exoticos.
  final GestationRepository? gestation;
  final GestationWriteRepository? gestationWrite;
  final FeedInventoryRepository? feed;
  final FeedWriteRepository? feedWrite;

  /// Los ejemplares exoticos reales, para el dashboard y el panel.
  final ExoticDashboardRepository? exotics;
  final ExoticWriteRepository? exoticsWrite;

  /// Registros de produccion (M15). Null sin sesion de Supabase: entonces
  /// Estadisticas no ofrece la seccion de produccion en vez de fallar.
  final AvicultureRecordsRepository? aviculture;

  /// Donde se guardan las unidades de produccion, si las hay.
  final ProductionUnitRepository? units;
  final RearingProjectRepository? rearingProjects;
  final PoultryFarmRepository? poultryFarms;

  /// Donde se guarda hasta donde vio la persona la campana. Null usa el
  /// almacen del telefono; las pruebas pasan uno en memoria.
  final InboxSeenStore? inboxSeenStore;

  /// Nulo cuando no hay sesion de Supabase: sin el, el expediente no
  /// ofrece las analiticas en vez de ofrecerlas y fallar al abrirlas.
  final LabRepository? laboratory;
  ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final neumorphic = model.settings.visualStyle == 'neu';
    // Tonos del modo oscuro: grafito
    // neutro con matiz violeta. Si se agrega un color oscuro nuevo, debe salir
    // de esta familia (#201F25, #25242A, #2A2932, #2E2D35, #34333B, #39383F) y
    // no del azul marino anterior, o la pantalla se vera de dos tonos.
    // Medidos sobre las capturas: fondo #201F25 y tarjetas #25242A.
    final background = dark
        ? VetColors.darkCanvas
        : (neumorphic ? neuBackground : VetColors.canvas);
    final surface = dark
        ? VetColors.darkSurface
        : (neumorphic ? neuBackground : VetColors.surface);
    // El tono elegido en Ajustes es la semilla del esquema, TAMBIEN en neu.
    //
    // Antes el neu ignoraba por completo model.settings.palette: sembraba con
    // un color fijo y encima machacaba primary, onPrimary, secondary y
    // tertiary con constantes. El selector de «Elige tu tema» guardaba el
    // indice, pintaba su chip como elegido y no cambiaba ni un pixel. Y como
    // visualStyle viene en 'neu' de fabrica, no cambiaba para nadie.
    //
    // 54bddae cambio CUAL era ese color fijo (de verde a morado), que es lo
    // que se ve hoy, pero el selector seguia muerto. Aqui se arregla lo otro:
    // el tono elegido manda. El morado sigue siendo lo que se ve por omision
    // porque es la semilla del indice 0.
    //
    // Fijar primary a mano era ademas lo que impedia que platform_review_test
    // comprobara algo: recorre las cinco paletas exigiendo 4.5:1 entre primary
    // y onPrimary, y las cinco le devolvian el mismo color. Al sembrar de
    // verdad, esa prueba pasa a medir las cinco, y por eso ya no hace falta
    // escoger a mano el #B69BFF de oscuro ni el #2A1055 de la tinta: M3 los
    // deriva y la prueba los verifica.
    //
    // Lo que el neu si conserva son las SUPERFICIES. El fondo, la placa y la
    // tinta son el ESTILO; el acento es otra decision, y es la que el
    // selector debe mandar.
    final scheme =
        ColorScheme.fromSeed(
          seedColor: paletteColors[model.settings.palette],
          brightness: brightness,
        ).copyWith(
          surface: neumorphic ? surface : null,
          onSurface: neumorphic && !dark ? neuInk : null,
        );
    final primary = scheme.primary;
    final violet = dark ? const Color(0xffc5afff) : const Color(0xff6144b5);
    final violetInk = dark ? const Color(0xff241343) : Colors.white;
    final pickerAction = neuButtonStyle(
      dark,
      base: primary,
      gradient: neuActionGradient(dark),
      ink: neuActionInk(dark),
      glow: neuGlow(dark),
    );
    final pickerShape = NeuRim(
      dark,
      borderRadius: BorderRadius.circular(26),
      side: BorderSide(color: primary.withValues(alpha: .16)),
    );
    Color selectedColor(Color active, Color idle) => WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.selected) ? active : idle,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // Hasta aqui el tema vivo no pasaba escala tipografica, asi que toda la
      // app corria con la de Material 3, donde un titulo pesa lo mismo que su
      // parrafo. Es la causa de que Caja y Formatos se lean como un muro de
      // texto. La escala es la misma que usa VetTheme, en un solo sitio.
      textTheme: VetTheme.textTheme(brightness, scheme),
      fontFamily: VetTheme.fontFamily,
      scaffoldBackgroundColor: neumorphic ? background : null,
      appBarTheme: neumorphic
          ? AppBarTheme(
              backgroundColor: background,
              surfaceTintColor: Colors.transparent,
              foregroundColor: dark ? null : neuInk,
            )
          : null,
      cardTheme: neumorphic
          // Las tarjetas de Material quedaban del color exacto del lienzo
          // y sin sombra, o sea invisibles: en Hospitalizacion, Vademecum
          // y otras setenta llamadas el contenido flotaba sin caja. Pasan a
          // placa levantada: un punto mas clara que el fondo y con sombra
          // suave. De CardTheme solo sale la sombra de abajo; el par
          // completo sigue siendo cosa de VetCard y WorkspacePanel.
          ? CardThemeData(
              color: neuRaised(dark, background),
              surfaceTintColor: Colors.transparent,
              // En oscuro la sombra baja: la placa ya se separa del lienzo
              // por su tono y una elevacion alta la hundia en un halo negro.
              elevation: dark ? 1 : 3,
              shadowColor: dark
                  ? const Color(0x4D000000)
                  : const Color(0x73A9B0C4),
              margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
            )
          : null,
      inputDecorationTheme: neumorphic
          ? InputDecorationTheme(
              floatingLabelBehavior: FloatingLabelBehavior.auto,
              filled: true,
              fillColor: surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: NeuInputBorder(dark: dark),
              enabledBorder: NeuInputBorder(dark: dark),
              focusedBorder: NeuInputBorder(
                dark: dark,
                borderSide: BorderSide(color: primary, width: 1.5),
              ),
              errorBorder: NeuInputBorder(
                dark: dark,
                borderSide: BorderSide(color: scheme.error),
              ),
              focusedErrorBorder: NeuInputBorder(
                dark: dark,
                borderSide: BorderSide(color: scheme.error, width: 1.5),
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
              floatingLabelStyle: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: primary,
              ),
              helperStyle: TextStyle(
                fontSize: 12,
                color: dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            )
          : null,
      // Relieve neu en los botones, desde el tema.
      //
      // Antes solo cuatro accesos de Inicio lo llevaban, puestos a mano con un
      // DecoratedBox alrededor en 486b526. El resto de la app seguia con la
      // elevacion de Material: una sombra sola hacia abajo, que no es relieve
      // neu y encima competia con las placas que si lo son. Ahora el degradado
      // entra por el tema y lo reciben los 155 FilledButton y los 123
      // OutlinedButton sin tocar una sola llamada.
      //
      // Lo que NO puede dar el tema es la sombra exterior: ver neuButtonStyle.
      //
      // El OutlinedButton pierde el trazo y gana la placa, como los cuatro
      // accesos; el degradado sale de la superficie y no
      // del primary porque un boton secundario no debe pesar como el primario.
      //
      // El TextButton se queda plano a proposito: es la accion de menor
      // jerarquia y levantarlo lo igualaria con los otros dos.
      filledButtonTheme: neumorphic
          ? FilledButtonThemeData(
              // El principal lleva el recorrido aqua → violeta de las
              // referencias; el tono elegido en Ajustes sigue mandando en
              // seleccion, foco, enlaces e iconos.
              style: neuButtonStyle(
                dark,
                base: scheme.primary,
                gradient: neuActionGradient(dark),
                ink: neuActionInk(dark),
                glow: neuGlow(dark),
              ),
            )
          : null,
      // Dos ramas llegaron aqui con una idea cada una y se quedan las dos
      // mitades buenas.
      //
      // El relieve es el degradado (ver neuButtonStyle): la otra rama uso la
      // elevacion de Material y su propio comentario lo admitia, «un
      // neumorfismo a media voz», porque de ButtonStyle solo sale la sombra
      // de abajo, no el brillo de arriba.
      //
      // La LINEA es de ella y se conserva: en reposo no hay ninguna, pero
      // aparece al elegir, pulsar o enfocar. Sin eso, un boton sin borde y
      // sin sombra exterior no acusa el foco, que es como se navega con
      // teclado o con mando.
      outlinedButtonTheme: neumorphic
          ? OutlinedButtonThemeData(
              style: ActionPastel.sky.style(dark).copyWith(
                side: WidgetStateProperty.resolveWith(_neuSide(primary)),
              ),
            )
          : null,
      // Los botones de linea y los chips llevaban un borde gris fijo que los
      // dejaba planos y con el contorno mas oscuro que su propio contenido:
      // la linea pesaba mas que la palabra. La regla pasa a ser la misma
      // para los tres controles de seleccion —linea solo cuando esta
      // elegido, y del primario— y en reposo se levantan en relieve en vez
      // de dibujarse con borde.
      //
      // El relieve que se puede pedir desde ButtonStyle es la sombra de
      // abajo, no el brillo de arriba: un neumorfismo a media voz. El
      // completo necesita pintar las dos sombras, que es lo que hace
      // NeuInputBorder en los campos y queda pendiente para estos.
      segmentedButtonTheme: neumorphic
          ? SegmentedButtonThemeData(
              style: ButtonStyle(
                side: WidgetStateProperty.resolveWith(_neuSide(primary)),
                shadowColor: WidgetStatePropertyAll(_neuShadow(dark)),
                elevation: WidgetStateProperty.resolveWith(_neuElevation),
              ),
            )
          : null,
      checkboxTheme: neumorphic
          ? CheckboxThemeData(
              shape: NeuCheckShape(primary, dark),
              side: WidgetStateBorderSide.resolveWith((states) {
                if (states.contains(WidgetState.disabled) ||
                    states.contains(WidgetState.error)) {
                  return null;
                }
                return states.contains(WidgetState.selected)
                    ? BorderSide.none
                    : BorderSide(color: scheme.outline, width: 1.5);
              }),
            )
          : null,
      radioTheme: neumorphic
          ? RadioThemeData(
              innerRadius: const WidgetStatePropertyAll(5),
              side: WidgetStateBorderSide.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) return null;
                final selected = states.contains(WidgetState.selected);
                return BorderSide(
                  width: selected ? 1.6 : 1.3,
                  color: selected ? primary : scheme.outline,
                );
              }),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) return null;
                return states.contains(WidgetState.selected)
                    ? Color.alphaBlend(primary.withValues(alpha: dark ? .32 : .22), surface)
                    : scheme.onSurface.withValues(alpha: .08);
              }),
            )
          : null,
      switchTheme: neumorphic
          ? SwitchThemeData(
              trackColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) return null;
                return states.contains(WidgetState.selected)
                    ? primary
                    : Color.alphaBlend(
                        scheme.onSurface.withValues(alpha: .12), surface,
                      );
              }),
              thumbColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) return null;
                return states.contains(WidgetState.selected)
                    ? scheme.onPrimary
                    : surface;
              }),
              thumbIcon: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) return null;
                return states.contains(WidgetState.selected)
                    ? Icon(Icons.check_rounded, color: primary)
                    : Icon(Icons.remove_rounded, color: scheme.onSurfaceVariant);
              }),
              trackOutlineWidth: const WidgetStatePropertyAll(1),
            )
          : null,
      chipTheme: neumorphic
          ? ChipThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              side: WidgetStateBorderSide.resolveWith(_neuSide(primary)),
              backgroundColor: surface,
              selectedColor: primary.withValues(alpha: dark ? .22 : .15),
              shadowColor: _neuShadow(dark),
              elevation: 2,
              pressElevation: 1,
            )
          : null,
      navigationBarTheme: neumorphic
          // La pestana activa se rellena con el color de resalte en
          // translucido y lleva un halo leve del mismo tono, segun la
          // referencia. Antes era una placa clara casi del color de
          // la barra: en el telefono costaba ver cual estaba elegida.
          ? NavigationBarThemeData(
              backgroundColor: surface,
              indicatorColor: primary.withValues(alpha: dark ? .26 : .18),
              indicatorShape: GlowRoundedBorder(
                glow: primary.withValues(
                  alpha: accentGlowOpacity(brightness),
                ),
                blur: accentGlowBlur(brightness) * .75,
                borderRadius: BorderRadius.circular(18),
              ),
              elevation: 0,
            )
          : null,
      // Los menus de Material comparten esquinas redondeadas. Los dropdowns
      // heredados usan el mismo radio de forma explicita.
      popupMenuTheme: neumorphic
          ? const PopupMenuThemeData(shape: neuPopupShape)
          : null,
      menuTheme: neumorphic
          ? const MenuThemeData(
              style: MenuStyle(shape: WidgetStatePropertyAll(neuPopupShape)),
            )
          : null,
      dropdownMenuTheme: neumorphic
          ? const DropdownMenuThemeData(
              menuStyle: MenuStyle(
                shape: WidgetStatePropertyAll(neuPopupShape),
              ),
            )
          : null,
      timePickerTheme: neumorphic
          ? TimePickerThemeData(
              shape: pickerShape,
              confirmButtonStyle: pickerAction,
              backgroundColor: surface,
              dialBackgroundColor: Color.alphaBlend(violet.withValues(alpha: .09), surface),
              dialHandColor: violet,
              hourMinuteShape: NeuRim(
                dark,
                inset: true,
                borderRadius: BorderRadius.circular(20),
              ),
              dialTextStyle: TextStyle(
                fontFamily: VetTheme.fontFamily,
                fontWeight: FontWeight.w600,
                fontSize: 15,
                shadows: [
                  Shadow(color: violet.withValues(alpha: .32), blurRadius: 5),
                ],
              ),
              dialTextColor: selectedColor(violetInk, scheme.onSurface),
              hourMinuteColor: selectedColor(primary, scheme.surfaceContainerHighest),
              hourMinuteTextColor: selectedColor(scheme.onPrimary, scheme.onSurface),
              dayPeriodColor: selectedColor(violet, Colors.transparent),
              dayPeriodTextColor: selectedColor(violetInk, scheme.onSurface),
              entryModeIconColor: primary,
            )
          : null,
      // Calendario: el dia elegido es una pastilla con el color primario
      // y el de hoy lleva solo el trazo, como en la maqueta de Agenda.
      datePickerTheme: neumorphic
          ? DatePickerThemeData(
              shape: pickerShape,
              confirmButtonStyle: pickerAction,
              headerBackgroundColor: Color.alphaBlend(primary.withValues(alpha: .15), surface),
              headerForegroundColor: scheme.onSurface,
              weekdayStyle: TextStyle(color: violet, fontWeight: FontWeight.w700),
              backgroundColor: surface,
              surfaceTintColor: Colors.transparent,
              dayShape: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? NeuRim(dark, borderRadius: BorderRadius.circular(14))
                    : RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              dayBackgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? neuActionGradient(dark).first
                    : null,
              ),
              dayForegroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? neuActionInk(dark)
                    : states.contains(WidgetState.disabled)
                    ? scheme.onSurface.withValues(alpha: .38)
                    : scheme.onSurface,
              ),
              todayBackgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? neuActionGradient(dark).first
                    : Colors.transparent,
              ),
              todayForegroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? neuActionInk(dark)
                    : primary,
              ),
              todayBorder: BorderSide(color: violet, width: 1.5),
            )
          : null,
      extensions: [
        WorkspaceStyle(neumorphic: neumorphic),
        AccentGlowStyle(enabled: neumorphic),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => SessionRouteGuard(
    auth: auth,
    usageFactory: usageFactory,
    builder: (context, navigatorKey) => ListenableBuilder(
    listenable: Listenable.merge([model, ?auth]),
    // Keep MaterialApp (and its Navigator/Element tree) stable across
    // auth and clinic updates. Re-keying it here disposed and recreated the
    // whole app subtree during ListenableBuilder notifications, which could
    // invalidate inherited dependencies while Flutter was rebuilding.
    builder: (context, _) => MaterialApp(
      navigatorKey: navigatorKey,
      title: 'VetDosis Pro',
      locale: model.settings.language == 'en'
          ? const Locale('en')
          : const Locale('es', 'MX'),
      supportedLocales: const [Locale('es', 'MX'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => UiLanguageScope(
        language: model.settings.language,
        child: registrationVerifier == null
            ? child ?? const SizedBox.shrink()
            : RegistrationConfirmationCoordinator(
                navigatorKey: navigatorKey,
                auth: auth,
                verify: registrationVerifier!,
                initialLink: initialRegistrationLink,
                onLanguageChanged: (value) => model.updateSettings(language: value),
                child: child ?? const SizedBox.shrink(),
              ),
      ),
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: model.themeMode,
      home:
          beta != null &&
              auth?.signedIn == true &&
              auth?.recoveringPassword != true
          ? BetaBoundary(
              key: ValueKey('beta:${auth!.repository.userId}'),
              repository: beta!,
              clinicId: auth!.active?.clinicId,
              canSponsor: auth!.active?.role == ClinicRole.admin,
              onSignOut: auth!.repository.signOut,
              onRefresh: () => auth!.refresh(),
              child: shell(context),
            )
          : shell(context),
    ),
  ),
  );

  Widget shell(BuildContext context) =>
      requireAuth &&
          (auth == null ||
              auth!.loadingMemberships ||
              !auth!.signedIn ||
              auth!.recoveringPassword ||
              auth!.active == null)
      ? auth?.signedIn == true || auth?.recoveringPassword == true
            ? AuthScreen(
                model: auth,
                configured: auth != null,
                onLanguageChanged: (value) =>
                    model.updateSettings(language: value),
              )
            : PublicWelcomeScreen(
                auth: auth,
                onLanguageChanged: (value) =>
                    model.updateSettings(language: value),
              )
      : ModuleAccessBoundary(
          member: auth?.active,
          repository: moduleAccess,
          revision: auth?.accessRevision ?? 0,
          builder: (access) => ClinicExperienceBoundary(
            member: auth?.active,
            repository: experienceRepository,
            revision: auth?.accessRevision ?? 0,
            builder: (experience, ready, reload) => CoreShell(
              model: model,
              auth: auth,
              moduleAccess: access,
              moduleAccessRepository: moduleAccess,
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
              units: units,
              rearingProjects: rearingProjects,
              poultryFarms: poultryFarms,
              inboxSeenStore: inboxSeenStore,
              personalDoses: personalDoses,
              doseStores: doseStores,
              patients: patients,
              hospital: hospital,
              hospitalAlerts: hospitalAlerts,
              hospitalPushService: hospitalPushService,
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
              googleDriveBackup: googleDriveBackup,
              ai: ai,
              subscriptions: subscriptions,
              support: support,
              experience: experience,
              experienceRepository: experienceRepository,
              experienceReady: ready,
              onExperienceSaved: reload,
            ),
          ),
        );
}

/// Armazon de la sesion iniciada: cabecera, navegacion, menu lateral y el
/// despacho de pantallas por nombre.
class CoreShell extends StatelessWidget {
  const CoreShell({
    super.key,
    required this.model,
    this.auth,
    this.personalDoses,
    this.doseStores,
    this.patients,
    this.hospital,
    this.hospitalAlerts,
    this.hospitalPushService,
    this.forms,
    this.identity,
    this.clinical,
    this.laboratory,
    this.prescribing,
    this.referenceLibrary,
    this.inventory,
    this.operations,
    this.clinicRegisters,
    this.clinicRegisterDrafts,
    this.personalSpace,
    this.attendance,
    this.backup,
    this.googleDriveBackup,
    this.ai,
    this.subscriptions,
    this.support,
    this.moduleAccess,
    this.moduleAccessRepository,
    this.experience,
    this.experienceRepository,
    this.experienceReady = false,
    this.onExperienceSaved,
    this.reviewCatalog,
    this.porcino,
    this.farm,
    this.farmWrite,
    this.gestation,
    this.gestationWrite,
    this.feed,
    this.feedWrite,
    this.exotics,
    this.exoticsWrite,
    this.units,
    this.rearingProjects,
    this.poultryFarms,
    this.aviculture,
    this.inboxSeenStore,
  });
  final CoreViewModel model;
  final AuthViewModel? auth;
  final PersonalDoseRepository? personalDoses;
  final DoseStoreFactory? doseStores;
  final PatientRepository? patients;
  final HospitalRepository? hospital;
  final HospitalAlerts? hospitalAlerts;
  final HospitalPushService? hospitalPushService;
  final FormRepository? forms;
  final IdentityRepository? identity;
  final ClinicalRepository? clinical;

  /// Nulo sin sesion de Supabase: entonces el expediente no ofrece
  /// las analiticas, en vez de ofrecerlas y fallar al abrirlas.
  final LabRepository? laboratory;
  final PrescribingRepository? prescribing;
  final ReferenceLibraryRepository? referenceLibrary;
  final InventoryRepository? inventory;
  final OperationsRepository? operations;
  final ClinicRegisterRepository? clinicRegisters;
  final ClinicalDraftStore? clinicRegisterDrafts;
  final PersonalSpaceRepository? personalSpace;
  final AttendanceRepository? attendance;
  final BackupRepository? backup;
  final drive_auth.DriveBackupClient? googleDriveBackup;
  final AiRepository? ai;
  final SubscriptionRepository? subscriptions;
  final SupportRepository? support;
  final ModuleAccess? moduleAccess;
  final ModuleAccessRepository? moduleAccessRepository;
  final ClinicExperience? experience;
  final ClinicExperienceRepository? experienceRepository;
  final bool experienceReady;
  final Future<void> Function()? onExperienceSaved;
  final ReviewCatalogRepository? reviewCatalog;
  final PorcinoRepository? porcino;

  /// Los lotes, eventos y registros reales de la granja.
  final ProductionFarmRepository? farm;

  /// Por donde el Dashboard Pecuario guarda lotes, registros y eventos.
  final ProductionWriteRepository? farmWrite;

  /// Gestaciones. Son compartidas: las usan produccion y exoticos.
  final GestationRepository? gestation;
  final GestationWriteRepository? gestationWrite;
  final FeedInventoryRepository? feed;
  final FeedWriteRepository? feedWrite;

  /// Los ejemplares exoticos reales, para el dashboard y el panel.
  final ExoticDashboardRepository? exotics;
  final ExoticWriteRepository? exoticsWrite;

  /// Registros de produccion (M15). Null sin sesion de Supabase: entonces
  /// Estadisticas no ofrece la seccion de produccion en vez de fallar.
  final AvicultureRecordsRepository? aviculture;

  /// Donde se guardan las unidades de produccion, si las hay.
  final ProductionUnitRepository? units;
  final RearingProjectRepository? rearingProjects;
  final PoultryFarmRepository? poultryFarms;

  /// Donde se guarda hasta donde vio la persona la campana. Null usa el
  /// almacen del telefono; las pruebas pasan uno en memoria.
  final InboxSeenStore? inboxSeenStore;

  /// Whether [member] still matches an online session allowed hospital access.
  bool hospitalWeightContext(ClinicMembership member) =>
      auth?.signedIn == true &&
      auth?.offline == false &&
      auth?.active?.userId == member.userId &&
      auth?.active?.clinicId == member.clinicId &&
      serverAllowed('Hospitalización') &&
      [
        ClinicRole.admin,
        ClinicRole.mvz,
        ClinicRole.auxiliar,
      ].contains(auth?.active?.role);

  bool get canChooseDosePatient =>
      hospital != null &&
      clinical != null &&
      auth?.active != null &&
      hospitalWeightContext(auth!.active!) &&
      serverAllowed('Cálculo rápido');

  Future<void> chooseDosePatient(BuildContext context, {bool quickArithmetic = false}) async {
    final member = auth?.active;
    if (!canChooseDosePatient || member == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => HospitalCalculationAccessScope(
          auth: auth!,
          member: member,
          initialAccess: moduleAccess,
          repository: moduleAccessRepository,
          builder: (routeContext, access) => HospitalDosePatientScreen(
            hospital: hospital!,
            clinical: clinical!,
            member: member,
            sessionChanges: access,
            contextIsCurrent: () => access.current,
            onCalculate: (weight, validate) => hospitalWeightCalculation(
              routeContext,
              weight,
              validate,
              contextIsCurrent: () => access.current,
              validateAccess: access.revalidate,
              quickArithmetic: quickArithmetic,
            ),
          ),
        ),
      ),
    );
  }

  bool get canChooseRegistryDosePatient =>
      patients is PatientWeightReader &&
      auth?.signedIn == true &&
      auth?.offline == false &&
      const [ClinicRole.admin, ClinicRole.mvz].contains(auth?.active?.role) &&
      serverAllowed('Pacientes') &&
      serverAllowed('Cálculo rápido');

  bool registryDoseSession(ClinicMembership member) =>
      canChooseRegistryDosePatient &&
      auth?.repository.userId == member.userId &&
      auth?.active?.userId == member.userId &&
      auth?.active?.clinicId == member.clinicId &&
      auth?.active?.role == member.role;

  HospitalCalculationAccess registryDoseAccess(ClinicMembership member) =>
      HospitalCalculationAccess(
        auth: auth!,
        member: member,
        initialAccess: moduleAccess,
        repository: moduleAccessRepository,
        requiredPage: 'Pacientes',
      );

  Future<RegistryDoseWeight?> chooseRegistryDoseWeight(BuildContext context) async {
    final member = auth?.active;
    final reader = patients;
    if (member == null || reader is! PatientWeightReader ||
        !registryDoseSession(member)) {
      return null;
    }
    final source = reader as PatientWeightReader;
    final access = registryDoseAccess(member);
    bool current() => registryDoseSession(member) && access.current;
    Future<bool> check() async => current() && await access.revalidate() && current();
    try {
      if (!await check() || !context.mounted) return null;
      final weight = await Navigator.push<RegistryDoseWeight>(
        context,
        MaterialPageRoute(
          builder: (_) => RegistryDoseWeightPicker(
            current: current,
            session: access,
            loadPatients: () async {
              if (!await check()) throw StateError('scope_changed');
              final rows = await source.weightPatients(member.clinicId);
              if (!current() || rows.any((p) => p.clinicId != member.clinicId)) {
                throw StateError('scope_changed');
              }
              return rows;
            },
            loadWeight: (patient) async {
              if (patient.clinicId != member.clinicId || !await check()) {
                throw StateError('scope_changed');
              }
              final rows = await source.weights(member.clinicId, patient.id);
              if (!current()) throw StateError('scope_changed');
              return RegistryDoseWeight.latest(patient, rows, today: DateTime.now());
            },
          ),
        ),
      );
      return current() ? weight : null;
    } finally {
      access.dispose();
    }
  }

  Future<bool> validateRegistryDoseWeight(RegistryDoseWeight weight) async {
    final member = auth?.active;
    final reader = patients;
    if (member == null || reader is! PatientWeightReader ||
        weight.patient.clinicId != member.clinicId ||
        !registryDoseSession(member)) {
      return false;
    }
    final access = registryDoseAccess(member);
    try {
      if (!await access.revalidate() || !registryDoseSession(member)) {
      return false;
    }
      final source = reader as PatientWeightReader;
      final patient = await source.weightPatient(member.clinicId, weight.patient.id);
      if (patient == null ||
          patient.clinicId != member.clinicId ||
          patient.id != weight.patient.id ||
          !registryDoseSession(member) ||
          !access.current) {
        return false;
      }
      final rows = await source.weights(member.clinicId, patient.id);
      if (!registryDoseSession(member) || !access.current) {
        return false;
      }
      final latest = RegistryDoseWeight.latest(patient, rows, today: DateTime.now());
      return latest != null && weight.sameMeasurement(latest);
    } catch (_) {
      return false;
    } finally {
      access.dispose();
    }
  }

  /// Opens the calculator after rechecking session, module access, and weight.
  ///
  /// [validate] must verify the persisted measurement; its errors propagate.
  /// Returns without navigation if access is unavailable or validation returns
  /// false. The calculator receives the same checks; completion waits for exit.
  Future<void> hospitalWeightCalculation(
    BuildContext context,
    RecordedPatientWeight weight,
    Future<bool> Function(RecordedPatientWeight) validate, {
    bool Function()? contextIsCurrent,
    Future<bool> Function()? validateAccess,
    bool quickArithmetic = false,
  }) async {
    final member = auth?.active;
    bool sessionCurrent() =>
        contextIsCurrent?.call() ??
        (member != null &&
            hospitalWeightContext(member) &&
            serverAllowed('Cálculo rápido'));
    if (member == null ||
        !sessionCurrent() ||
        member.clinicId != weight.clinicId) {
      return;
    }
    Future<bool> current(RecordedPatientWeight value) async {
      if (!sessionCurrent()) {
        return false;
      }
      if (validateAccess != null && !await validateAccess()) return false;
      final valid = await validate(value);
      return valid && sessionCurrent();
    }

    if (!await current(weight) || !context.mounted) return;
    if (quickArithmetic) {
      final approved = await Navigator.push<DoseMathSeed>(context, MaterialPageRoute(
        builder: (_) => DoseInputReviewScreen(
          seed: DoseMathSeed(weight: weight.kg, patientName: weight.patientName,
            recordedWeight: true, sourceText: 'Peso registrado: ${weight.kg} kg · ${VetFormat.dateTimeFromIso(weight.observedAt.toIso8601String())}'),
          validate: () => current(weight),
        ),
      ));
      if (approved == null || !context.mounted || !await current(weight)) return;
      if (!context.mounted) return;
      await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Cálculo rápido')),
        body: SingleChildScrollView(padding: const EdgeInsets.all(20),
          child: DoseMathTools(visualReference: _neu(context), showHeading: false, initialInputs: approved, validateInputs: () => current(weight))),
      )));
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Cálculo con peso registrado')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: DoseScreen(
              clinicId: member.clinicId,
              userId: member.userId,
              personalRepository: personalDoses,
              admin: member.role == ClinicRole.admin,
              recordedWeight: weight,
              validateRecordedWeight: current,
              onReviewPatientInstructions:
                  hospitalAlerts != null && patients != null
                  ? (patientId) async {
                      if (!sessionCurrent() ||
                          (validateAccess != null && !await validateAccess())) {
                        return;
                      }
                      if (!context.mounted || !sessionCurrent()) return;
                      // Reuse the complete hospital module, including prescription actions.
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      model.navigate('Hospitalización', patientId: patientId);
                    }
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  // Authorization is independent of the clinic's navigation preferences.
  bool serverAllowed(String page) =>
      navigationAllowed(page, auth?.active, moduleAccess);

  Set<String> get selectedWorkAreas =>
      experienceReady ? (experience?.workAreas ?? model.settings.workAreas) : model.settings.workAreas;
  bool get selectedIncludeAdmin => experienceReady ? (experience?.includeAdmin ?? model.settings.includeAdmin) : model.settings.includeAdmin;
  bool branchEnabled(ClinicalBranch value) => value == ClinicalBranch.management || selectedWorkAreas.contains(value.areaId);
  ClinicalBranch get selectedBranch => branchEnabled(model.branch) ? model.branch : ClinicalBranch.management;
  bool areaPageVisible(String page) => switch (page) {
    'Producción y grandes especies' || 'Dashboard Pecuario' || 'Producción pecuaria' => selectedWorkAreas.contains('production'),
    'Exóticos' || 'Dashboard Exóticos' => selectedWorkAreas.contains('exotic'),
    _ => true,
  };
  bool allowed(String page) =>
      serverAllowed(page) && (experience?.visible(page) ?? true) && areaPageVisible(page);
  PersonalProfileRepository? get activeProfiles {
    final repo = auth?.repository;
    return auth?.offline == false && repo is PersonalProfileRepository
        ? repo as PersonalProfileRepository
        : null;
  }

  Future<void> openPendingCenter(BuildContext context) async {
    final session = auth;
    final member = session?.active;
    if (session == null || member == null) return;
    final access = PendingAccess(session);
    final area = selectedBranch;
    final offline = session.offline;
    bool current() {
      if (!context.mounted) return false;
      final shell = context.findAncestorWidgetOfExactType<CoreShell>();
      return access.current && session.offline == offline && selectedBranch == area &&
          shell != null && identical(shell.auth, session) &&
          shell.moduleAccess == moduleAccess &&
          shell.experience?.revision == experience?.revision &&
          shell.selectedBranch == area;
    }
    await Navigator.push<void>(context, MaterialPageRoute(builder: (pageContext) =>
      PendingCenterScreen(
        clinicName: member.displayName,
        unavailableSources: [
          if (allowed('Hospitalización') && (clinicRegisterDrafts == null || hospital == null))
            'Hospitalización local',
        ],
        sources: pendingSources(
          scope: SyncScope(member.userId, member.clinicId),
          allowed: (route) => current() && allowed(route),
          sync: session.syncStore,
          drafts: clinicRegisterDrafts,
          hospitalDrafts: clinicRegisterDrafts != null && hospital != null
              ? HospitalDraftStore(clinicRegisterDrafts!, member) : null,
          operations: operations,
          offline: session.offline,
          clinicalAccess: [ClinicRole.admin, ClinicRole.mvz, ClinicRole.auxiliar].contains(member.role),
          clinicRegistersAvailable: clinicRegisters != null && !member.isPersonal,
        ),
        isCurrent: current,
        sessionChanges: Listenable.merge([session, model]),
        verifyAccess: access.verify,
        onOpen: (entry) {
          final route = entry.route;
          if (!current() || route == null || !allowed(route)) return;
          // RCP opens the existing patient workspace; the case/episode remains
          // visible in the center for explicit selection, never guessed here.
          if (route == 'Hospitalización' && offline) {
            ScaffoldMessenger.of(pageContext).showSnackBar(const SnackBar(
              content: Text('El borrador se conserva en este dispositivo. Reconecta para comprobar la estancia y continuar en Hospitalización.'),
            ));
            return;
          }
          if (route == emergencyPendingRoute && offline) {
            Navigator.pushReplacement<void, void>(pageContext, MaterialPageRoute(
              builder: (_) => ResuscitationRecoveryScreen(auth: session, store: clinicRegisterDrafts),
            ));
          } else {
            Navigator.pop(pageContext);
            model.navigate(route, patientId: entry.patientId, stayId: entry.stayId);
          }
        },
      ),
    ));
  }

  Future<void> openUniversalSearch(BuildContext context) async {
    final session = auth;
    final member = session?.active;
    if (session == null || member == null) return;
    final revision = session.accessRevision;
    final clinic = member.clinicId;
    final offline = session.offline;
    final area = selectedBranch;
    bool current() {
      final active = session.active;
      if (!context.mounted ||
          session.repository.userId != member.userId ||
          active?.userId != member.userId ||
          active?.clinicId != clinic ||
          active?.role != member.role ||
          session.accessRevision != revision ||
          session.offline != offline ||
          selectedBranch != area) {
        return false;
      }
      // The toolbar is built by a Builder below CoreShell, not by its element.
      final shell = context.findAncestorWidgetOfExactType<CoreShell>();
      return shell != null &&
          identical(shell.auth, session) &&
          shell.moduleAccess == moduleAccess &&
          shell.experience?.revision == experience?.revision &&
          shell.selectedBranch == area;
    }
    final canPatients = patients != null && allowed('Pacientes');
    final canAgenda = operations != null && allowed('Agenda');
    final canInventory = inventory != null && allowed('Inventario');
    final scopes = <SearchScope>[
      if (canPatients && !offline) ...[
        SearchScope.patients,
        SearchScope.owners,
      ],
      if (canAgenda && !offline) SearchScope.appointments,
      if (canInventory && !offline) SearchScope.inventory,
      if (allowed('Vademécum')) SearchScope.catalog,
      SearchScope.destinations,
    ];
    final unavailable = <SearchScope>{
      if (canPatients && offline) ...[
        SearchScope.patients,
        SearchScope.owners,
      ],
      if (canAgenda && offline) SearchScope.appointments,
      if (canInventory && offline) SearchScope.inventory,
    };
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => UniversalSearchScreen(
          scopes: scopes,
          unavailable: unavailable,
          offline: offline,
          sessionChanges: Listenable.merge([session, model]),
          isSessionCurrent: current,
          onRestart: () async {
            Navigator.of(context).pop();
            await Future<void>.delayed(Duration.zero);
            if (context.mounted) await openUniversalSearch(context);
          },
          load: (scope) async {
            if (!current()) return const <SearchHit>[];
            final hits = await clinicSearchHits(
              scope,
              clinic: clinic,
              patients: patients,
              operations: operations,
              inventory: inventory,
              allowed: (page) => current() && allowed(page),
            );
            if (!current()) return const <SearchHit>[];
            return hits;
          },
          onOpen: (hit) {
            final route = hit.route ?? (hit.patientId != null ? 'Pacientes' : null);
            if (!current() || route == null || !allowed(route)) return;
            model.navigate(route, patientId: hit.patientId);
          },
        ),
      ),
    );
  }

  Future<void> openCalculationActions(BuildContext context) async {
    final member = auth?.active;
    if (member == null) return;
    final clinician = [ClinicRole.admin, ClinicRole.mvz].contains(member.role);
    final actions = <CalculationQuickAction>{
      if (allowed('Cálculo rápido') && clinician) CalculationQuickAction.scanner,
      if (inventory != null && auth?.offline == false && allowed('Escanear producto')) CalculationQuickAction.priceScanner,
      if (allowed('Operaciones de dosis')) CalculationQuickAction.arithmetic,
      if (allowed('Cálculo rápido') && clinician) CalculationQuickAction.rapidDose,
      if (allowed('Cálculo rápido')) CalculationQuickAction.commercial,
      if (allowed('Cálculo rápido') && clinician) CalculationQuickAction.activeIngredient,
      if (allowed('Cálculos clínicos') && clinician) CalculationQuickAction.clinicalTools,
    };
    if (actions.isEmpty) return;
    final choice = await showCalculationQuickActions(context, actions: actions);
    final active = auth?.active;
    if (choice == null || !context.mounted || active == null ||
        active.userId != member.userId || active.clinicId != member.clinicId || active.role != member.role) {
      return;
    }
    ModuleAccess? refreshedAccess = moduleAccess;
    if (moduleAccessRepository != null) {
      try {
        refreshedAccess = ModuleAccess.read(await moduleAccessRepository!.workspace(member.clinicId));
      } catch (_) { return; }
      if (!context.mounted || auth?.active?.userId != member.userId ||
          auth?.active?.clinicId != member.clinicId || auth?.active?.role != member.role) {
        return;
      }
    }
    final page = choice == CalculationQuickAction.priceScanner ? 'Escanear producto' : choice == CalculationQuickAction.arithmetic ? 'Operaciones de dosis' : choice == CalculationQuickAction.clinicalTools ? 'Cálculos clínicos' : 'Cálculo rápido';
    if (!navigationAllowed(page, auth?.active, refreshedAccess) || !allowed(page)) return;
    Widget content;
    String title;
    switch (choice) {
      case CalculationQuickAction.priceScanner:
        if (inventory == null || auth!.offline) return;
        title = 'Escáner de precios';
        content = SingleChildScrollView(padding: const EdgeInsets.all(20), child: QuickScanScreen(repository: inventory!, member: member));
      case CalculationQuickAction.scanner:
        title = 'Escanear etiqueta';
        content = SingleChildScrollView(padding: const EdgeInsets.all(20),
          child: DoseLabelScannerScreen(member: member, personalRepository: personalDoses, offline: auth!.offline));
      case CalculationQuickAction.arithmetic:
        title = 'Operaciones de dosis';
        content = DoseMathMenu(visualReference: _neu(context));
      case CalculationQuickAction.commercial:
        await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const CommercialPackageDoseScreen()));
        return;
      case CalculationQuickAction.activeIngredient:
        title = 'Dosis por principio activo';
        content = const FarmacologicoDoseLoader();
      case CalculationQuickAction.rapidDose:
        title = 'Dosis rápida';
        content = const RapidDocumentedDoseLoader();
      case CalculationQuickAction.clinicalTools:
        model.navigate('Cálculos clínicos');
        return;
    }
    if (!context.mounted) return;
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => Scaffold(
      appBar: AppBar(title: Text(title)), body: AppHeadingScope(screen: title, child: content),
    )));
  }

  Future<void> openAccount(BuildContext context) async {
    if (auth == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ClinicAccountScreen(
          model: auth!,
          personalSpaceBuilder: (_) => PersonalSpaceScreen(
            memberships: auth!.memberships,
            repository: auth!.offline ? null : personalSpace,
            medical: !auth!.offline && operations is StaffMedicalRepository
                ? operations as StaffMedicalRepository
                : null,
          ),
          identityBuilder: (_) => Column(
            children: [
              if (auth!.repository.userId != null)
                ProfileHeader(
                  userId: auth!.repository.userId!,
                  repository: identity,
                  title: auth!.active?.displayName,
                  subtitle: auth!.active?.role.label,
                ),
              if (auth!.repository.userId != null)
                ProfileAppearance(
                  key: ValueKey(auth!.repository.userId),
                  userId: auth!.repository.userId!,
                  repository: identity,
                ),
              if (auth!.active != null)
                ClinicIdentity(
                  key: ValueKey(
                    '${auth!.active!.clinicId}:${auth!.active!.role}',
                  ),
                  member: auth!.active!,
                  repository: forms,
                  identity: identity,
                  editable: true,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget bottomNavigation(BuildContext context) {
    final shortcut = _calculationActionButton(context);
    final directAi = shortcut == null && showsAiAction && auth?.offline != true;
    final fallback = allowed('Ajustes') ? ('Ajustes', VetIcons.sliders)
        : ('Información de la app', VetIcons.info);
    final destinations = <(String, IconData)>[
      ('Inicio', VetIcons.home),
      if (allowed('Agenda')) ('Agenda', VetIcons.calendar),
      if (allowed('Pacientes')) ('Pacientes', VetIcons.paw),
      if (shortcut == null && allowed('Cálculos')) ('Cálculos', VetIcons.mathOps),
      if (directAi) ('Asistente IA', VetIcons.sparkles) else fallback,
    ];
    if (shortcut != null) {
      // Keep both sides balanced when only one clinical destination is visible.
      if (destinations.length.isOdd) {
        destinations.insert(allowed('Agenda') ? 2 : 1, ('Mi cuenta', VetIcons.userCircle));
      }
      destinations.insert(destinations.length ~/ 2, ('Rayo', VetIcons.quickActions));
    }
    final page = switch (model.screen) {
      'Hospitalización' when allowed('Pacientes') => 'Pacientes',
      'Cálculo rápido' ||
      'Consulta rápida de dosis' ||
      'Dosis por principio activo' ||
      'Vademécum' ||
      'Operaciones de dosis' ||
      'Cálculos clínicos' => 'Cálculos',
      'Producción y grandes especies' ||
      'Dashboard Pecuario' ||
      'Producción pecuaria' ||
      'Exóticos' ||
      'Dashboard Exóticos' => 'Inicio',
      _ => model.screen,
    };
    final selected = destinations.indexWhere((entry) => entry.$1 == page);
    final neu = _neu(context);
    final compact =
        _compactHeader(context) ||
        (shortcut != null && MediaQuery.sizeOf(context).width < 460);
    final raised = neu && shortcut != null;
    final soft = neu && Theme.of(context).brightness == Brightness.light &&
        !MediaQuery.highContrastOf(context);
    final bar = NavigationBar(
      animationDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : null,
      height: neu ? (raised ? 72 : (compact ? 60 : 72)) : null,
      indicatorColor: selected < 0 ? Colors.transparent : soft ? const Color(0x3500bdb4) : neu ? Theme.of(context).colorScheme.primary : null,
      backgroundColor: neu ? Colors.transparent : null,
      surfaceTintColor: neu ? Colors.transparent : null,
      elevation: neu ? 0 : null,
      labelBehavior: compact
          ? NavigationDestinationLabelBehavior.alwaysHide
          : NavigationDestinationLabelBehavior.alwaysShow,
      selectedIndex: selected >= 0 ? selected : destinations.length - 1,
      onDestinationSelected: (index) {
        final route = destinations[index].$1;
        if (route == 'Mi cuenta') {
          openAccount(context);
        } else if (route != 'Rayo') {
          model.navigate(route);
        }
      },
      destinations: [
        for (final entry in destinations)
          if (entry.$1 == 'Rayo')
            Align(alignment: raised ? Alignment.topCenter : Alignment.center,
                child: SizedBox.square(dimension: raised ? 52 : 48, child: shortcut))
          else
            NavigationDestination(
            icon: Icon(entry.$2),
            selectedIcon: Icon(
              entry.$2,
              color: selected < 0 ? Theme.of(context).colorScheme.onSurfaceVariant : soft ? const Color(0xff006562) : neu ? Theme.of(context).colorScheme.onPrimary : null,
            ),
            // «Asistente IA» no cabe en el hueco de 72 px de un telefono y
            // se recortaba contra el borde de la pantalla. El destino es el
            // mismo; solo cambia la etiqueta visible, y el tooltip conserva
            // el nombre completo para lectores de pantalla.
            label: entry.$1 == 'Asistente IA' ? 'Asistente' : entry.$1 == 'Información de la app' ? 'Info' : entry.$1,
            tooltip: entry.$1 == 'Asistente IA' ? 'Asistente IA' : null,
          ),
      ],
    );
    return neu
        ? GlassDock(raised: raised, child: selected < 0 ? bar : DockSelection(bar: bar))
        : SafeArea(top: false, child: bar);
  }

  LocalAction? get localLaunch => model.launchFor(auth?.active);

  LocalTools? get localTools {
    final session = auth;
    final member = session?.active;
    if (session == null || member == null || session.offline) return null;
    final access = PendingAccess(session);
    final revision = session.accessRevision;
    final targets = <LocalTarget>{
      if (patients != null && allowed('Pacientes')) LocalTarget.patients,
      if (operations != null && allowed('Agenda')) ...[
        LocalTarget.agenda, LocalTarget.book,
        if (operations is ServiceContactRepository) LocalTarget.reminder,
      ],
      if (allowed('Vademécum')) ...[LocalTarget.reference, LocalTarget.brand],
      if (allowed('Cálculo rápido') || allowed('Operaciones de dosis') ||
          allowed('Cálculos clínicos')) LocalTarget.calculations,
    };
    return LocalTools(targets, (context, action) async {
      const denied = FormatException('Revisa tu conexión y el acceso al módulo.');
      bool current() {
        if (!context.mounted || !access.current || session.offline ||
            revision != session.accessRevision ||
            !identical(member, session.active) ||
            ModalRoute.of(context)?.isCurrent == false) {
          return false;
        }
        final shell = context.findAncestorWidgetOfExactType<CoreShell>();
        return shell != null && identical(shell.auth, session) &&
            shell.moduleAccess == moduleAccess &&
            shell.experience?.revision == experience?.revision;
      }
      if (!current() || !targets.contains(action.target)) throw denied;
      if (action.appointment?.problem case final problem?) {
        throw FormatException(problem);
      }
      if ((action.appointment?.name ?? action.query).length > 100) {
        throw const FormatException('Usa hasta 100 caracteres para buscar.');
      }
      FocusManager.instance.primaryFocus?.unfocus();
      if (action.target == LocalTarget.calculations) {
        await openCalculationActions(context);
        return;
      }
      final page = action.target.route;
      if (moduleAccessRepository case final source?) {
        try {
          final latest = ModuleAccess.read(await source.workspace(member.clinicId));
          if (!navigationAllowed(page, member, latest)) throw denied;
        } catch (_) {
          throw denied;
        }
      }
      if (!context.mounted || !current() || !allowed(page)) throw denied;
      final host = AssistantHost.of(context);
      if (host?.panel == true) host!.minimize();
      model.navigate(page, launch: (member, action));
    });
  }

  PatientIntake? get patientIntake {
    final session = auth;
    final member = session?.active;
    final repo = patients;
    if (session == null || member == null || repo == null ||
        !allowed('Pacientes') || !PatientAccess(member.role).createPatient) {
      return null;
    }
    final access = PendingAccess(session);
    return PatientIntake(
      member: member,
      session: session,
      repository: repo,
      current: () => access.current && !session.offline && allowed('Pacientes'),
      verifyModule: () async {
        final source = moduleAccessRepository;
        if (source == null) return allowed('Pacientes');
        final latest = ModuleAccess.read(await source.workspace(member.clinicId));
        return navigationAllowed('Pacientes', member, latest);
      },
      navigate: (id) => model.navigate('Pacientes', patientId: id),
    );
  }

  @override
  Widget build(BuildContext context) => ProductUsageRoutePresence(
    module: auth?.active != null && allowed(model.screen)
        ? productUsageModuleForScreen(model.screen) : null,
    child: Theme(
    data: homePilotTheme(Theme.of(context)),
    child: showsAiAction && auth?.offline != true
        ? AssistantHost(
            key: ValueKey((auth!.active!.userId, auth!.active!.clinicId, auth!.active!.role)),
            scope: '${auth!.active!.userId}:${auth!.active!.clinicId}',
            module: model.screen,
            openMain: () => model.navigate('Asistente IA'),
            chat: AiScreen(
              patientIntake: patientIntake,
              localTools: localTools,
              repository: ai!,
              member: auth!.active!,
              preferredProvider: experience?.defaultAiProvider,
            ),
            child: Builder(builder: _buildShell),
          )
        : Builder(builder: _buildShell),
    ),
  );

  /// Si la barra lleva el boton de cuenta.
  bool get showsAccountAction => auth != null;

  /// Si la barra lleva el boton del asistente de IA.
  bool get showsAiAction =>
      ai != null && auth?.active != null && allowed('Asistente IA');

  /// Cuantos botones lleva la barra a la derecha.
  ///
  /// De aqui salen tanto el `actions` como el ancho que le queda al titulo,
  /// para que no se calculen por separado y acaben discrepando.
  /// Si la barra lleva el boton de avisos.
  bool get showsNoticesAction =>
      auth?.active != null && allowed('Anuncios y avisos');

  bool get showsSearchAction => auth?.active != null;

  int get barActions =>
      (showsSearchAction ? 1 : 0) +
      (showsAccountAction ? 1 : 0) +
      (showsNoticesAction ? 1 : 0);

  static bool _neu(BuildContext context) =>
      Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true;

  /// La hoja del contenido: en Neu sube con esquinas redondeadas sobre la
  /// banda de marca que continua la de la barra.
  Widget _sheet(BuildContext context, Widget child) {
    if (model.screen == 'Inicio' && auth?.active != null &&
        auth?.offline == false && auth?.active?.role != ClinicRole.revisor) {
      child = PawRefresh(child: child);
    }
    child = AppHeadingScope(screen: model.screen, child: child);
    if (!_neu(context)) return child;
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: screenHeaderGradient(theme)),
      // Material y no Container: los ListTile de dentro pintan su fondo y
      // sus ondas sobre el Material mas cercano, y un color intermedio se
      // los taparia.
      child: Material(
        color: theme.scaffoldBackgroundColor,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: child,
      ),
    );
  }

  bool get _showsCalculationAction {
    final available =
        allowed('Cálculo rápido') ||
        allowed('Operaciones de dosis') ||
        (inventory != null &&
            auth?.offline == false &&
            allowed('Escanear producto'));
    const hidden = {
      'Asistente IA',
      'Escanear etiqueta para dosis',
      'Consulta rápida de dosis',
      'Dosis por principio activo',
      'Caja',
      'Escanear producto',
      'Exóticos',
      'Dashboard Exóticos',
    };
    return auth?.active != null && available && !hidden.contains(model.screen);
  }

  Widget? _calculationActionButton(BuildContext context) {
    if (!_showsCalculationAction ||
        AssistantHost.of(context)?.panel == true ||
        MediaQuery.viewInsetsOf(context).bottom > 0) {
      return null;
    }
    final member = auth!.active!;
    final scope = '${member.userId}.${member.clinicId}.${selectedBranch.name}';
    final options = <RayItem>[
      if (allowed('Hospitalización')) ('Hospitalización', VetIcons.hospital),
      if (allowed('Vademécum')) ('Vademécum', VetIcons.capsule),
      if (showsAiAction) ('Asistente IA', VetIcons.aiSpark),
      if (allowed('Receta')) ('Receta', VetIcons.document),
      if (allowed('Cálculos')) ('Cálculos', VetIcons.mathOps),
      if (allowed('Inventario')) ('Inventario', VetIcons.layers),
      if (allowed('Formatos')) ('Formatos', VetIcons.documentCheck),
    ];
    return RadialShortcuts(
      key: ValueKey((scope, model.screen, auth!.accessRevision)),
      scope: scope,
      options: options,
      onSelect: (route) {
        if (!context.mounted || auth?.active != member || !_showsCalculationAction) return;
        if (route == rayCalculations) {
          openCalculationActions(context);
        } else if (allowed(route)) {
          model.navigate(route);
        }
      },
    );
  }

  String get _shellTitle => switch (model.screen) {
    'Consulta rápida de dosis' => 'Dosis rápida',
    'Dosis por principio activo' => 'Principio activo',
    'Dashboard Pecuario' ||
    'Producción pecuaria' ||
    'Producción y grandes especies' => 'Producción',
    _ => model.screen,
  };

  bool _compactHeader(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 380 ||
      MediaQuery.textScalerOf(context).scale(16) > 20;

  double _toolbarHeight(BuildContext context) {
    if (auth?.active == null) return 56;
    final scaler = MediaQuery.textScalerOf(context);
    final theme = Theme.of(context);
    final compact = _compactHeader(context);
    final clinicHeight =
        scaler.scale(theme.textTheme.labelSmall?.fontSize ?? 11) * 1.4;
    if (compact && model.screen == 'Inicio') {
      return math.max(
        58,
        scaler.scale(_compactBrandStyle(theme).fontSize ?? 14) * 1.2 +
            clinicHeight +
            10,
      );
    }
    final style =
        theme.appBarTheme.titleTextStyle ??
        theme.textTheme.titleLarge ??
        const TextStyle(fontSize: 22);
    final width = screenTitleAvailableWidth(
      MediaQuery.sizeOf(context).width -
          MediaQuery.paddingOf(context).horizontal +
          (compact ? 24 : 0),
      barActions - (compact && showsSearchAction ? 1 : 0),
    );
    final lines = screenTitleFit(
      _shellTitle,
      width,
      style,
      scaler: scaler,
    ).lines;
    final titleHeight = model.screen == 'Inicio'
        ? 44.0
        : scaler.scale(style.fontSize ?? 22) * 1.4 * lines;
    return math.max(compact ? 58 : 68, titleHeight + clinicHeight + 16);
  }

  TextStyle _compactBrandStyle(ThemeData theme) =>
      (theme.textTheme.titleSmall ?? const TextStyle(fontSize: 14)).copyWith(
        height: 1.2,
        fontWeight: FontWeight.w700,
      );

  Widget _compactHomeBrand(BuildContext context) {
    final theme = Theme.of(context);
    final clinic = auth?.active?.clinicName;
    return Row(
      key: const ValueKey('compact-home-brand'),
      children: [
        const VetDosisMark(
          key: ValueKey('compact-home-mark'),
          size: 30,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'VetDosis Pro',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _compactBrandStyle(theme),
              ),
              if (clinic != null)
                Text(
                  clinic,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _homeBrand(BuildContext context) {
    if (_compactHeader(context)) return _compactHomeBrand(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: VetDosisBrand(),
        ),
        if (auth?.active != null)
          Text(
            auth!.active!.clinicName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
      ],
    );
  }

  List<Widget> _headerActions(BuildContext context) => [
    if (showsSearchAction && !_compactHeader(context))
      IconButton(
        tooltip: 'Buscar en la clínica',
        icon: _neu(context)
            ? Container(
                key: const ValueKey('shell-search-plate'),
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: neuShadows(
                    Theme.of(context).brightness == Brightness.dark,
                    depth: .5,
                  ),
                ),
                child: Icon(
                  VetIcons.search,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              )
            : const Icon(VetIcons.search),
        onPressed: () => openUniversalSearch(context),
      ),
    if (showsAccountAction)
      IconButton(
        tooltip: 'Mi cuenta y clínicas',
        icon: AccountAvatar(
          userId: auth!.repository.userId ?? 'signed-out',
          repository: identity,
        ),
        onPressed: () => openAccount(context),
      ),
    // El asistente bajo a la barra inferior; este hueco es la campana.
    // Despliega las notificaciones personales recientes (anuncios,
    // mensajes, tareas asignadas y cambios a sus turnos) con un
    // marcador de nuevas; «Anuncios y avisos» queda al pie del menu.
    if (showsNoticesAction)
      NotificationBellMenu(
        key: ValueKey('bell:${auth!.active!.userId}:${auth!.active!.clinicId}'),
        source: TeamInboxSource(
          operations: operations,
          duty: auth!.repository is TeamDutyRepository
              ? auth!.repository as TeamDutyRepository
              : null,
        ),
        seenStore: inboxSeenStore ?? const PrefsInboxSeenStore(),
        clinicId: auth!.active!.clinicId,
        userId: auth!.active!.userId,
        refreshKey: model.screen,
        onOpenAll: () => model.navigate('Anuncios y avisos'),
        onOpenItem: (item) {
          final route = item.route;
          if (route != null) {
            model.navigate(route);
          } else if (auth!.repository is TeamDutyRepository) {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    TeamDutyScreen(model: auth!, clinic: auth!.active!),
              ),
            );
          }
        },
        // Sobre la banda el degradado del icono se perderia: en Neu
        // va dentro de una placa del color del lienzo, como los
        // botones de cabecera de las referencias.
        iconBuilder: (context, _) => _neu(context)
            ? Container(
                key: const ValueKey('shell-notice-plate'),
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: neuShadows(
                    Theme.of(context).brightness == Brightness.dark,
                    depth: .5,
                  ),
                ),
                child: BrandGradientIcon(
                  VetIcons.bell,
                  size: 20,
                  background: Theme.of(context).scaffoldBackgroundColor,
                ),
              )
            : BrandGradientIcon(VetIcons.bell),
      ),
  ];

  List<Widget> _sizedHeaderActions(BuildContext context) => [
    for (final action in _headerActions(context))
      SizedBox(
        width: 48,
        child: Center(child: SizedBox.square(dimension: 48, child: action)),
      ),
  ];

  Widget _buildShell(BuildContext context) => PopScope(
    canPop: model.screen == 'Inicio' && AssistantHost.of(context)?.panel != true,
    onPopInvokedWithResult: (didPop, result) {
      final assistant = AssistantHost.of(context);
      if (!didPop && assistant?.panel == true) {
        assistant!.minimize();
        return;
      }
      if (!didPop) model.navigate('Inicio');
    },
    child: Scaffold(
      appBar: AppBar(
        // En Neu la barra lleva la banda de marca y la hoja del contenido
        // sube sobre ella; en Clasico se queda con el color del tema.
        backgroundColor: _neu(context) ? Colors.transparent : null,
        scrolledUnderElevation: _neu(context) ? 0 : null,
        flexibleSpace: _neu(context)
            ? DecoratedBox(
                decoration: BoxDecoration(
                  gradient: screenHeaderGradient(Theme.of(context)),
                ),
                child: const SizedBox.expand(),
              )
            : null,
        // El alto se calcula con la misma regla que usa ScreenTitle para
        // decidir si el nombre cabe en una linea o necesita dos. Si no, un
        // titulo de dos lineas se recorta contra una barra pensada para una.
        //
        // El ancho disponible descuenta la hamburguesa y los dos botones de
        // la derecha, que es lo que de verdad deja libre la barra.
        toolbarHeight: _toolbarHeight(context),
        titleSpacing: _compactHeader(context) ? 4 : null,
        title: model.screen == 'Inicio'
            ? _homeBrand(context)
            : ScreenTitle(
                screen: _shellTitle,
                clinic: auth?.active?.clinicName,
              ),
        actions: _sizedHeaderActions(context),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              // En Neu el cajon abre con la misma banda de marca que la
              // barra, con el logotipo dentro; en Clasico sigue el renglon.
              if (_neu(context))
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: screenHeaderGradient(Theme.of(context)),
                  ),
                  child: const Align(
                    alignment: Alignment.centerLeft,
                    child: VetDosisBrand(),
                  ),
                )
              else ...[
                const ListTile(
                  title: Text('VetDosis Pro'),
                  subtitle: Text('Tu espacio veterinario'),
                ),
                const Divider(),
              ],
              if (_compactHeader(context) && showsSearchAction)
                Builder(
                  builder: (drawerContext) => ListTile(
                    leading: const Icon(VetIcons.search),
                    title: const Text('Buscar en la clínica'),
                    onTap: () {
                      Scaffold.of(drawerContext).closeDrawer();
                      openUniversalSearch(context);
                    },
                  ),
                ),
              if (auth?.active != null)
                Builder(builder: (pendingContext) => ListTile(
                  leading: const Icon(VetIcons.inbox),
                  title: const Text('Centro de pendientes'),
                  onTap: () {
                    Scaffold.of(pendingContext).closeDrawer();
                    openPendingCenter(context);
                  },
                )),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                child: GlassSurface(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                        child: Text(
                          'Área de trabajo',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      for (final branch in ClinicalBranch.values.where(branchEnabled))
                        WorkAreaTile(
                          key: ValueKey(branch),
                          branch: branch,
                          selected: selectedBranch == branch,
                          onTap: () {
                            Navigator.pop(context);
                            model.selectBranch(branch);
                          },
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: SectionMenu(
                  hideWorkAreaGroups: true,
                  currentPage: model.screen,
                  member: auth?.active,
                  access: moduleAccess,
                  experience: experience,
                  workAreas: selectedWorkAreas,
                  includeAdmin:
                      selectedIncludeAdmin,
                  onNavigate: (page) {
                    Navigator.pop(context);
                    model.navigate(page);
                  },
                  onAccount: auth == null
                      ? null
                      : () {
                          Navigator.pop(context);
                          openAccount(context);
                        },
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: bottomNavigation(context),
      body: AssistantStage(
        child: _sheet(
        context,
        SafeArea(
        bottom: !_neu(context),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Builder(
              builder: (bodyContext) => ListView(
              physics: model.screen == 'Inicio' ? const AlwaysScrollableScrollPhysics() : null,
              key: ValueKey((
                auth?.active?.userId,
                auth?.active?.clinicId,
                selectedBranch,
                model.screen,
              )),
              padding: EdgeInsets.all(_compactHeader(context) ? 14 : 20),
              // One page owns these stateful sections and their models. Keep
              // them mounted while scrolling instead of lazily disposing a
              // section and reusing its already-disposed model on return.
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                if (auth?.offline == true) ...[
                  const SoftPanel(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Sin conexión · Acceso guardado. La gestión del equipo requiere conexión.',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => auth!.refresh(),
                    child: const Text('Reintentar conexión'),
                  ),
                  if (auth?.active != null &&
                      [ClinicRole.admin, ClinicRole.mvz, ClinicRole.auxiliar]
                          .contains(auth!.active!.role))
                    TextButton(
                      onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
                        builder: (_) => ResuscitationRecoveryScreen(auth: auth!))),
                      child: const Text('Recuperar registros locales de RCP'),
                    ),
                  const SizedBox(height: 16),
                ],
                if (model.screen == 'Inicio') ...[
                  HomePracticeLayout(
                    clinic: auth?.active == null || auth!.active!.role == ClinicRole.revisor
                        ? null
                        : VetCard(
                            accent: VetColors.brandAqua,
                            glassPanel: true,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClinicIdentity(
                                  key: ValueKey((
                                    auth!.active!.userId,
                                    auth!.active!.clinicId,
                                    auth!.active!.role,
                                  )),
                                  member: auth!.active!,
                                  repository: forms,
                                  identity: identity,
                                ),
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  children: [
                                    ActiveProfessional(
                                      member: auth!.active!,
                                      profiles: activeProfiles,
                                    ),
                                    TextButton.icon(
                                      onPressed: () => openAccount(context),
                                      icon: const Icon(VetIcons.clinic),
                                      label: const Text('Mi cuenta y clínicas'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                    selector: HomePracticeSelector(
                      selected: selectedBranch,
                      workAreas: selectedWorkAreas,
                      onChanged: model.selectBranch,
                    ),
                  ),
                ] else if (![
                  'Más',
                  'Producción y grandes especies',
                  'Dashboard Pecuario',
                  'Producción pecuaria',
                  'Exóticos',
                  'Dashboard Exóticos',
                ].contains(model.screen))
                  DropdownButtonFormField<ClinicalBranch>(
                    borderRadius: neuDropdownRadius(context),
                    initialValue: selectedBranch,
                    key: ValueKey(selectedBranch),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Rama de trabajo',
                      border: OutlineInputBorder(),
                    ),
                    items: ClinicalBranch.values.where(branchEnabled)
                        .map(
                          (branch) => DropdownMenuItem(
                            value: branch,
                            child: Text(
                              branch.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (branch) {
                      if (branch != null) model.selectBranch(branch);
                    },
                  ),
                const SizedBox(height: 28),
                if (auth?.active != null &&
                    moduleAccess != null &&
                    !serverAllowed(model.screen))
                  const Text(
                    'Este apartado no está disponible con tus permisos actuales.',
                  )
                else if (auth?.active != null &&
                    (!(experience?.visible(model.screen) ?? true) || !areaPageVisible(model.screen)) &&
                    !(model.screen == 'Hospitalización' &&
                        serverAllowed('Hospitalización')))
                  const Text(
                    'Este apartado está oculto en los ajustes de esta clínica.',
                  )
                else if (model.screen == 'Inicio')
                  ...home(context)
                else if (model.screen == 'Modo revisión')
                  auth?.active != null &&
                          reviewCatalog != null &&
                          allowed('Modo revisión')
                      ? ReviewCatalogScreen(
                          key: ValueKey(
                            'review:${auth!.active!.userId}:${auth!.active!.clinicId}',
                          ),
                          repository: reviewCatalog!,
                          clinic: auth!.active!.clinicId,
                          user: auth!.active!.userId,
                          offline: auth!.offline,
                            canManageClinic:
                                auth!.active!.role == ClinicRole.admin,
                        )
                      : const Text(
                          'El modo revisión requiere una cuenta autorizada y conexión.',
                        )
                else if (model.screen == 'Más')
                  SectionMenu(
                    member: auth?.active,
                    access: moduleAccess,
                    experience: experience,
                      workAreas:
                          selectedWorkAreas,
                      includeAdmin:
                          selectedIncludeAdmin,
                    initialGroup: selectedBranch == ClinicalBranch.management
                        ? 'Administración y finanzas'
                        : null,
                    onNavigate: model.navigate,
                      onAccount: auth == null
                          ? null
                          : () => openAccount(context),
                  )
                else if (model.screen == 'Planeación financiera')
                  allowed('Planeación financiera')
                      ? FinancialPlanningPanel(
                          key: ValueKey(
                            '${auth?.active?.userId}:${auth?.active?.clinicId}',
                          ),
                        )
                      : const Text(
                          'Este apartado no está disponible con tus permisos actuales.',
                        )
                else if (model.screen == 'Cálculos')
                  CalculationMenu(
                    member: auth?.active,
                    access: moduleAccess,
                    experience: experience,
                    onNavigate: model.navigate,
                  )
                else if (model.screen == 'Producción y grandes especies' || model.screen == 'Dashboard Pecuario' || model.screen == 'Producción pecuaria')
                  ProductionMenu(
                    profiles: activeProfiles,
                    isVisible: allowed,
                    referenceLibrary: referenceLibrary,
                    member: auth?.active,
                    access: moduleAccess,
                    onNavigate: model.navigate,
                    porcino: porcino,
                    farm: farm,
                    farmWrite: farmWrite,
                    gestation: gestation,
                    gestationWrite: gestationWrite,
                    feed: feed,
                    feedWrite: feedWrite,
                    units: units,
                    rearingProjects: rearingProjects,
                    poultryFarms: poultryFarms,
                    initialViewDashboard: model.screen == 'Dashboard Pecuario' || model.screen == 'Producción pecuaria',
                  )
                else if (model.screen == 'Exóticos' ||
                    model.screen == 'Dashboard Exóticos')
                  ExoticsMenu(
                    referenceLibrary: referenceLibrary,
                    allowed: allowed('Exóticos'),
                    repository: exotics,
                    writeRepository: exoticsWrite,
                    gestation: gestation,
                    gestationWrite: gestationWrite,
                    member: auth?.active,
                    initialViewDashboard:
                        model.screen == 'Dashboard Exóticos',
                    onNavigate: model.navigate,
                    // El puente entre paneles solo se ofrece a quien de verdad
                    // lleva las dos areas; al resto no le aparece.
                    tambienPecuario:
                        (experience?.workAreas ?? model.settings.workAreas)
                            .contains('production'),
                  )
                else if (model.screen == 'Cálculo rápido')
                  auth == null ||
                          [
                            ClinicRole.admin,
                            ClinicRole.mvz,
                          ].contains(auth!.active?.role)
                      ? DoseScreen(
                          key: ValueKey(
                            '${auth?.active?.userId}:${auth?.active?.clinicId}',
                          ),
                          quick: true,
                          canReadCommercial: allowed('Vademécum'),
                          personalRepository: personalDoses,
                          clinicId: auth?.active?.clinicId,
                          userId: auth?.active?.userId,
                          admin: auth?.active?.role == ClinicRole.admin,
                          offline: auth?.offline ?? false,
                          onChooseRegistryWeight: canChooseRegistryDosePatient
                              ? () => chooseRegistryDoseWeight(context)
                              : null,
                          validateRegistryWeight: validateRegistryDoseWeight,
                          onChoosePatient: canChooseDosePatient
                              ? () => chooseDosePatient(context)
                              : null,
                        )
                      : const Text(
                          'El cálculo clínico requiere acceso de MVZ o administrador.',
                        )
                else if (model.screen == 'Consulta rápida de dosis')
                  auth == null || [ClinicRole.admin, ClinicRole.mvz].contains(auth!.active?.role)
                      ? const RapidDocumentedDoseLoader(embedded: true)
                      : const Text('El cálculo clínico requiere acceso de MVZ o administrador.')
                else if (model.screen == 'Dosis por principio activo')
                  auth == null || [ClinicRole.admin, ClinicRole.mvz].contains(auth!.active?.role)
                      ? const FarmacologicoDoseLoader(embedded: true)
                      : const Text('El cálculo clínico requiere acceso de MVZ o administrador.')
                else if (model.screen == 'Escanear etiqueta para dosis')
                  auth?.active != null && allowed('Cálculo rápido')
                      ? DoseLabelScannerScreen(
                          member: auth!.active!,
                          personalRepository: personalDoses,
                          offline: auth!.offline,
                        )
                      : const Text(
                          'La lectura de etiquetas para dosis requiere acceso de MVZ o administrador.',
                        )
                else if (model.screen == 'Vademécum')
                  VademecumScreen(
                    initialQuery: localLaunch?.query ?? '',
                    commercial: localLaunch?.target == LocalTarget.brand,
                    key: localLaunch != null ? ObjectKey(localLaunch) : ValueKey(
                      'vademecum:${auth?.active?.userId}:${auth?.active?.clinicId}',
                    ),
                    catalog: AssetCatalogRepository(),
                    personal: personalDoses,
                    clinicId: auth?.active?.clinicId,
                    userId: auth?.active?.userId,
                    admin: auth?.active?.role == ClinicRole.admin,
                    canCalculate:
                        auth?.active == null ||
                        allowed('Cálculo rápido') && [
                          ClinicRole.admin,
                          ClinicRole.mvz,
                        ].contains(auth?.active?.role),
                    // El revisor comprueba la pauta calculando la dosis del
                    // empaque; no calcula la dosis clínica por paciente.
                    canCalculateManufacturer:
                        auth?.active == null ||
                        [
                          ClinicRole.admin,
                          ClinicRole.mvz,
                          ClinicRole.revisor,
                        ].contains(auth?.active?.role),
                    offline: auth?.offline ?? false,
                    enableCatalogSync: true,
                  )
                else if (model.screen == 'Operaciones de dosis')
                  auth == null ||
                          [
                            ClinicRole.admin,
                            ClinicRole.mvz,
                          ].contains(auth!.active?.role)
                      ? DoseMathMenu(
                          visualReference: model.settings.visualStyle == 'neu',
                          embedded: true,
                        )
                      : const Text(
                          'El cálculo clínico requiere acceso de MVZ o administrador.',
                        )
                else if (model.screen == 'Cálculos clínicos')
                  auth == null ||
                          [
                            ClinicRole.admin,
                            ClinicRole.mvz,
                          ].contains(auth!.active?.role)
                      ? CalculationScreen(
                          patients:
                              auth?.offline == false && allowed('Pacientes')
                              ? patients
                              : null,
                          onFluidReminder:
                              hospital != null &&
                                  auth?.offline == false &&
                                  allowed('Hospitalización')
                              ? (patientId, summary) => model.navigate(
                                  'Hospitalización',
                                  patientId: patientId,
                                  instructions: summary,
                                )
                              : null,
                          referenceLibrary: referenceLibrary,
                          clinicId: auth?.active?.clinicId,
                          branch: selectedBranch == ClinicalBranch.management
                              ? ClinicalBranch.small
                              : selectedBranch,
                          key: ValueKey(
                            '$selectedBranch:${auth?.active?.userId}:${auth?.active?.clinicId}',
                          ),
                        )
                      : const Text(
                          'Los cálculos clínicos requieren acceso de MVZ o administrador.',
                        )
                else if (model.screen == 'Pacientes')
                  patients != null && auth?.active != null
                      ? auth!.offline
                            ? const Text(
                                'Los expedientes requieren conexión por ahora. Reconecta para consultar o guardar datos.',
                              )
                            : PatientsScreen(
                                focusPatientId: model.activityPatientId,
                                initialSearch: localLaunch?.query ?? '',
                                ai: ai,
                                key: localLaunch != null ? ObjectKey(localLaunch) : ValueKey(
                                  '${auth!.active!.userId}:${auth!.active!.clinicId}:${auth!.active!.role.name}:${model.activityPatientId ?? ''}',
                                ),
                                onOpenDoseCalculations: doseStores == null
                                    ? null
                                    : (patient) async {
                                        final member = auth!.active!;
                                        await Navigator.push<void>(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                PatientDoseCalculationsScreen(
                                                  patient: patient,
                                                  clinicId: member.clinicId,
                                                  actorId: member.userId,
                                                  store: doseStores!(
                                                    member.clinicId,
                                                  ),
                                                ),
                                          ),
                                        );
                                      },
                                repository: patients!,
                                member: auth!.active!,
                                canOpenActivity: allowed,
                                  onOpenActivity:
                                      (destination, patientId) async {
                                  if (allowed(destination)) {
                                    model.navigate(
                                      destination,
                                      patientId: patientId,
                                    );
                                  }
                                },
                                onOpenLab:
                                    laboratory != null &&
                                        allowed('Analíticas')
                                    ? (patient) async {
                                        await Navigator.push(
                                          context,
                                          MaterialPageRoute<void>(
                                            builder: (_) => LabScreen(
                                              repository: laboratory!,
                                              clinicId:
                                                  auth!.active!.clinicId,
                                              patientId: patient.id,
                                              patientName: patient.name,
                                              referenceLibrary:
                                                  referenceLibrary,
                                            ),
                                          ),
                                        );
                                      }
                                    : null,
                                onOpenMedicationRegister:
                                    canOpenMedicationRegister
                                    ? (patient) => openPatientMedicationRegister(
                                        context, auth!.active!, patient,
                                      )
                                    : null,
                                onOpenClinical:
                                    clinical != null && forms != null
                                    ? (patient) async {
                                        await Navigator.push(
                                          context,
                                          MaterialPageRoute<void>(
                                            builder: (_) => ClinicalScreen(
                                              repository: clinical!,
                                              personalDoses: personalDoses,
                                              prescribing: prescribing,
                                              referenceLibrary:
                                                  referenceLibrary,
                                              forms: forms!,
                                              member: auth!.active!,
                                              patientId: patient.id,
                                            ),
                                          ),
                                        );
                                      }
                                    : null,
                              )
                      : const Text(
                          'Conecta tu cuenta y clínica para abrir pacientes.',
                        )
                else if (model.screen == 'Hospitalización')
                  _hospitalSection(context)
                else if (model.screen == 'Control de RPBI' || model.screen == 'Protocolos de la clínica')
                  _clinicRegisterSection(context)
                else if (model.screen == 'Urgencias y cuidados críticos')
                  _clinicalEntrySection(context, ClinicalEntryTarget.emergency)
                else if (model.screen == 'Anestesia y analgesia')
                  _clinicalEntrySection(context, ClinicalEntryTarget.anesthesia)
                else if (model.screen == 'Receta')
                  _prescriptionSection()
                else if (model.screen == 'Formatos')
                  forms != null && patients != null && auth?.active != null
                      ? auth!.offline
                            ? const Text(
                                'Los formatos y las firmas requieren conexión. No se guardan documentos sensibles offline.',
                              )
                            : FormsScreen(
                                ai: ai,
                                personalDoses: personalDoses,
                                referenceLibrary: referenceLibrary,
                                repository: forms!,
                                clinical: clinical,
                                prescribing: prescribing,
                                patients: patients!,
                                member: auth!.active!,
                              )
                      : const Text(
                          'Conecta tu cuenta y clínica para abrir formatos.',
                        )
                else if (model.screen == 'Escanear producto')
                  inventory != null &&
                          auth?.active != null &&
                          auth?.offline != true &&
                          allowed('Escanear producto')
                      ? QuickScanScreen(
                          repository: inventory!,
                          member: auth!.active!,
                          onOpenLabelScanner: allowed('Cálculo rápido')
                              ? () => model.navigate(
                                  'Escanear etiqueta para dosis',
                                )
                              : null,
                        )
                      : const Text(
                          'Conecta tu cuenta y verifica el acceso a inventario para escanear productos.',
                        )
                  else if (model.screen == 'Inventario' ||
                      model.screen == 'Caja')
                  inventory != null && auth?.active != null
                      ? auth!.offline
                            ? const Text(
                                'Inventario, ventas y caja requieren conexión para confirmar saldos y permisos.',
                              )
                            : InventoryScreen(
                                identity: identity,
                                ai: ai,
                                key: ValueKey('inventory:${model.screen}'),
                                initialSection: model.screen == 'Caja'
                                    ? 'cash'
                                    : 'stock',
                                repository: inventory!,
                                member: auth!.active!,
                              )
                      : const Text(
                          'Conecta tu cuenta y clínica para abrir inventario.',
                        )
                else if (model.screen == 'Agenda telefónica')
                  operations != null &&
                          auth?.active != null &&
                          auth?.offline != true
                      ? ContactDirectoryScreen(
                          embedded: true,
                          repository: operations!,
                          member: auth!.active!,
                        )
                      : const Text(
                          'El directorio de la clínica requiere cuenta y conexión.',
                        )
                else if (model.screen == 'Productividad y semana')
                  operations is ProductivityRepository &&
                          auth?.active != null &&
                          auth?.offline != true
                      ? ProductivityScreen(
                          embedded: true,
                          repository: operations as ProductivityRepository,
                          member: auth!.active!,
                          ai: ai,
                        )
                      : const Text(
                          'La planificación semanal requiere cuenta y conexión.',
                        )
                else if (model.screen == 'Promociones')
                  operations != null &&
                          auth?.active != null &&
                          auth?.offline != true
                      ? PromotionsScreen(
                          embedded: true,
                          repository: operations!,
                          member: auth!.active!,
                          ai: ai,
                        )
                      : const Text(
                          'Las promociones requieren cuenta y conexión.',
                        )
                else if (model.screen == 'Agenda' ||
                    model.screen == 'Equipo y avisos' ||
                    model.screen == 'Anuncios y avisos' ||
                    model.screen == 'Pendientes del equipo' ||
                    model.screen == 'Servicios' ||
                    model.screen == 'Proveedores')
                  operations != null &&
                          auth?.active != null &&
                          auth?.offline != true
                      ? OperationsScreen(
                          ai: ai,
                          initialSearch: localLaunch?.query ?? '',
                          initialDay: localLaunch?.day,
                          initialAppointment: localLaunch?.appointment,
                          prepareReminder: localLaunch?.target == LocalTarget.reminder,
                          key: localLaunch != null ? ObjectKey(localLaunch) : ValueKey(
                            'operations:${model.screen}:${auth?.active?.clinicId}:${auth?.active?.userId}:${model.activityPatientId}',
                          ),
                          initialSection: model.screen == 'Servicios'
                              ? 'services'
                              : model.screen == 'Proveedores'
                              ? 'suppliers'
                              : model.screen == 'Equipo y avisos'
                              ? 'messages'
                              : model.screen == 'Anuncios y avisos'
                              ? 'notices'
                              : model.screen == 'Pendientes del equipo'
                              ? 'tasks'
                              : 'appointments',
                          initialPatientId: model.activityPatientId,
                          onNavigate: model.navigate,
                          canOpenInventory: allowed('Inventario'),
                          canOpenSales: allowed('Caja'),
                          repository: operations!,
                          member: auth!.active!,
                          onOpenDuty: auth!.repository is TeamDutyRepository
                              ? () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => TeamDutyScreen(
                                      model: auth!,
                                      clinic: auth!.active!,
                                    ),
                                  ),
                                )
                              : null,
                          onOpenPatient:
                              patients != null && allowed('Pacientes')
                              ? (id) async {
                                  final member = auth!.active!;
                                  final patientTheme = homePilotTheme(
                                    Theme.of(context),
                                  );
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => Theme(
                                        data: patientTheme,
                                        child: Scaffold(
                                          appBar: AppBar(
                                            title: const Text(
                                              'Paciente de la cita',
                                            ),
                                          ),
                                          body: SingleChildScrollView(
                                            padding: const EdgeInsets.all(20),
                                            child: PatientsScreen(
                                              ai: ai,
                                              repository: patients!,
                                              member: member,
                                              initialPatientId: id,
                                              onOpenMedicationRegister:
                                                  canOpenMedicationRegister
                                                  ? (patient) =>
                                                      openPatientMedicationRegister(
                                                        context, member, patient,
                                                      )
                                                  : null,
                                              onOpenClinical:
                                                  clinical != null && forms != null
                                                  ? (patient) async {
                                                      final current = auth!.active;
                                                      if (auth!.offline ||
                                                          current?.clinicId != member.clinicId ||
                                                          current?.userId != member.userId ||
                                                          current?.role != member.role ||
                                                          patient.clinicId != member.clinicId ||
                                                          !allowed('Pacientes')) {
                                                        return;
                                                      }
                                                      await Navigator.push<void>(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (_) => ClinicalScreen(
                                                            repository: clinical!,
                                                            forms: forms!,
                                                            member: member,
                                                            patientId: patient.id,
                                                            personalDoses: personalDoses,
                                                            prescribing: prescribing,
                                                            referenceLibrary: referenceLibrary,
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  : null,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              : null,
                        )
                      : const Text(
                          'Conecta tu cuenta y clínica para abrir operación y agenda.',
                        )
                else if (model.screen == 'Control de asistencia')
                  attendance != null &&
                          auth?.active != null &&
                          auth?.offline != true
                      ? AttendanceScreen(
                          repository: attendance!,
                          member: auth!.active!,
                        )
                      : const Text(
                          'El control de asistencia requiere conexión con el servidor.',
                        )
                else if (model.screen == 'Estadísticas')
                  DashboardScreen(
                    key: ValueKey((
                      auth?.active?.userId,
                      auth?.active?.clinicId,
                      auth?.active?.role,
                      auth?.offline,
                      moduleAccess,
                      experience?.revision,
                    )),
                    model: DashboardViewModel(
                      member: auth?.active,
                      operations: operations,
                      inventory: inventory,
                      hospital: hospital,
                      patients: patients,
                      backup: allowed('Estadísticas') ? backup : null,
                      attendance: attendance,
                      // M15 y altas: los datos ya existen en la app; aquí
                      // solo se cablean a la pantalla de Estadísticas.
                      aviculture: aviculture,
                      history: hospital is HospitalHistoryRepository
                          ? hospital as HospitalHistoryRepository
                          : null,
                      moduleAccess: moduleAccess,
                    ),
                    offline: auth?.offline ?? false,
                    statisticsOnly: true,
                    isVisible: allowed,
                    identity: identity,
                    experience: experience,
                    onNavigate: model.navigate,
                  )
                else if (model.screen == 'Respaldo' ||
                    model.screen == 'Estadísticas y respaldo')
                  backup != null &&
                          allowed(model.screen) &&
                          auth?.offline != true
                      ? BackupScreen(
                          key: ValueKey(
                            'backup-${auth!.active!.userId}-${auth!.active!.clinicId}',
                          ),
                          identity: identity,
                          repository: backup!,
                          googleDrive: googleDriveBackup,
                          rearingProjects: rearingProjects,
                          member: auth!.active!,
                          backupOnly: model.screen == 'Respaldo',
                        )
                      : const Text(
                          'Las estadísticas y el respaldo requieren conexión y permiso vigente.',
                        )
                else if (model.screen == 'Asistente IA')
                  showsAiAction && auth?.offline != true
                      ? const SizedBox.shrink()
                      : const Text('El asistente requiere cuenta y conexión.')
                else if (model.screen == 'Planes')
                  subscriptions != null &&
                          auth?.active != null &&
                          auth?.offline != true
                      ? SubscriptionScreen(
                          repository: subscriptions!,
                          member: auth!.active!,
                          onOpenCatalog: () => model.navigate('Producto y costos'),
                        )
                      : const Text('Los planes requieren cuenta y conexión.')
                else if (model.screen == 'Producto y costos')
                  ProductScreen(onNavigate: model.navigate)
                else if (model.screen == 'Inicio guiado')
                  GuidedStartScreen(
                      scope:
                          '${auth?.active?.userId}:${auth?.active?.clinicId}',
                    onNavigate: (page) {
                      if (page == 'Mi cuenta' && auth != null) {
                        openAccount(context);
                      } else {
                        model.navigate(page);
                      }
                    },
                  )
                else if (model.screen == 'Ayuda y soporte')
                  support != null &&
                          auth?.active != null &&
                          auth?.offline != true
                      ? SupportScreen(
                          repository: support!,
                          member: auth!.active!,
                          mode: SupportMode.chat,
                            helpPanel: ai is StarterAiRepository && ai != null
                              ? StarterHelpPanel(
                                  patientIntake: patientIntake,
                                  localTools: localTools,
                                  repository: ai as StarterAiRepository,
                                  chats: ai!,
                                  clinic: auth!.active!.clinicId,
                                  onHumanSupport: () => openSupportForm(
                                    context,
                                    repository: support!,
                                    member: auth!.active!,
                                  ),
                                )
                              : null,
                        )
                      : const Text(
                          'El soporte requiere cuenta y conexión. Puedes consultar Producto y costos o Inicio guiado sin enviar datos.',
                        )
                else if (model.screen == 'Información de la app')
                  const AppInfoScreen()
                else if (model.screen == 'Ajustes')
                  ...settings(context)
                else
                  ...pending(context),
                  ],
                ),
              ],
            ),
            ),
          ),
        ),
        ),
      )),
    ),
  );

  String get dashboardAreaId => selectedBranch.areaId ?? 'shared';

  bool get canCustomizeDashboard =>
      auth?.active != null &&
      auth?.active?.role != ClinicRole.revisor &&
      (selectedBranch == ClinicalBranch.small ||
          selectedBranch == ClinicalBranch.management) &&
      allowed('Inicio') &&
      dashboardHomeModules.any((module) => allowed(module.route));

  Future<void> openDashboardPreferences(BuildContext context) async {
    final member = auth?.active;
    if (member == null || !canCustomizeDashboard) return;
    final area = dashboardAreaId;
    final eligible = dashboardHomeModules
        .where((module) => allowed(module.route))
        .toList(growable: false);
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DashboardPreferencesScreen(
          member: member,
          areaId: area,
          eligibleModules: eligible,
        ),
      ),
    );
  }

  List<Widget> home(BuildContext context) => [
    if (auth?.active?.role == ClinicRole.revisor)
      ListTile(
        leading: const Icon(VetIcons.clipboardChecks),
        title: const Text('Modo revisión de catálogos'),
        subtitle: const Text(
          'Datos sin verificar; comenta los errores por fila.',
        ),
        onTap: () => model.navigate('Modo revisión'),
      ),
    if (auth?.active?.role != ClinicRole.revisor) ...[
      _ModuleSearch(
        member: auth?.active,
        moduleAccess: moduleAccess,
        experience: experience,
        onNavigate: model.navigate,
      ),
      DashboardScreen(
        key: ValueKey((
          auth?.active?.userId,
          auth?.active?.clinicId,
          auth?.active?.role,
          auth?.offline,
          moduleAccess,
          experience?.revision,
          dashboardAreaId,
        )),
        areaId: dashboardAreaId,
        showWorkspaceLabel: false,
        model: DashboardViewModel(
          member: auth?.active,
          operations: operations,
          inventory: inventory,
          hospital: hospital,
          patients: patients,
          backup: backup,
          attendance: attendance,
          // Mismos datos que la pantalla de Estadísticas, para que el
          // desplegable «Ver estadísticas» del Inicio muestre lo mismo.
          aviculture: aviculture,
          history: hospital is HospitalHistoryRepository
              ? hospital as HospitalHistoryRepository
              : null,
          moduleAccess: moduleAccess,
        ),
        offline: auth?.offline ?? false,
        header:
            auth?.active == null ||
                model.repository is! PersonalProfileRepository
            ? null
            : BirthdayBanner(
                repository: model.repository as PersonalProfileRepository,
                userId: auth!.active!.userId,
                clinicId: auth!.active!.isPersonal
                    ? null
                    : auth!.active!.clinicId,
              ),
        // El Inicio Neu es el predeterminado de la linea nueva; el piloto
        // sigue pudiendo apagarse con --dart-define=HOME_PILOT=false.
        homePilot: const bool.fromEnvironment('HOME_PILOT', defaultValue: true),
        alerts: hospitalAlerts,
        isVisible: allowed,
        identity: identity,
        experience: experience,
        onNavigate: model.navigate,
      ),
      FirstStepsBanner(
        key: ValueKey(
          'guide:${auth?.active?.userId}:${auth?.active?.clinicId}',
        ),
        scope: '${auth?.active?.userId}:${auth?.active?.clinicId}',
        onOpen: () => model.navigate('Inicio guiado'),
      ),
    ],
  ];

  Widget _clinicRegisterSection(BuildContext context) {
    final member = auth?.active;
    if (member == null || clinicRegisters == null || auth?.offline != false ||
        member.isPersonal || member.role == ClinicRole.revisor) {
      return const Text('Conecta tu clínica con los permisos del módulo para consultar sus registros.');
    }
    return ClinicRegisterScreen(
      key: ValueKey((model.screen, member.userId, member.clinicId)),
      repository: clinicRegisters!, member: member, pendingStore: clinicRegisterDrafts,
      kind: model.screen == 'Control de RPBI' ? ClinicRegisterKind.rpbi : ClinicRegisterKind.protocol,
      isCurrent: () => auth?.repository.userId == member.userId &&
        auth?.active?.clinicId == member.clinicId &&
        auth?.active?.userId == member.userId &&
        auth?.active?.role == member.role && auth?.offline == false,
    );
  }

  Widget _clinicalEntrySection(BuildContext context, ClinicalEntryTarget target) {
    if (clinical == null || forms == null || auth?.active == null ||
        !serverAllowed('Pacientes')) {
      return const Text('Conecta tu cuenta y clínica para abrir el expediente clínico.');
    }
    if (![ClinicRole.admin, ClinicRole.mvz, ClinicRole.auxiliar]
        .contains(auth!.active!.role)) {
      return const Text('Este módulo requiere acceso clínico.');
    }
    if (auth!.offline) {
      return const Text('Reconecta para consultar o registrar procedimientos clínicos.');
    }
    final emergency = target == ClinicalEntryTarget.emergency;
    final categories = emergency
        ? const <(String,String,IconData,Color)>[
            ('Ingreso y triaje','Recepción, valoración inicial y registro.',VetIcons.firstAidKit,VetColors.brandAqua),
            ('Evaluación e intervención','Hallazgos y reevaluación del episodio.',VetIcons.clipboardList,VetColors.brandSky),
            ('RCP','Registro de reanimación y eventos.',VetIcons.heartPulse,VetColors.lilac),
            ('Transfusión','Registro y seguimiento vinculado al caso.',VetIcons.drop,VetColors.pink),
            ('Toxicología e intoxicaciones','Exposición y hallazgos; registro descriptivo.',VetIcons.flask,VetColors.violet),
          ]
        : const <(String,String,IconData,Color)>[
            ('Evaluación preanestésica','Antecedentes, exploración, ASA registrado por MVZ.',VetIcons.clipboardCheck,VetColors.brandAqua),
            ('Plan anestésico y analgesia','Plan por etapas y contingencias.',VetIcons.document,VetColors.brandSky),
            ('Equipamiento y monitorización','Registro de equipo y mediciones.',VetIcons.heartPulse,VetColors.lilac),
            ('Complicaciones y recuperación','Incidencias, seguimiento y alta definidos por el MVZ.',VetIcons.checkCircle,VetColors.mint),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VetCard(
          accent: emergency ? VetColors.brandSky : VetColors.lilac,
          glassPanel: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VetSectionHeader(title: emergency ? 'Abrir episodio' : 'Abrir procedimiento',
                icon: emergency ? VetIcons.firstAidKit : VetIcons.heartPulse),
              Text(emergency
                  ? 'Selecciona el caso del paciente para abrir o continuar un episodio de urgencias.'
                  : 'Selecciona el caso del paciente para abrir o continuar un procedimiento anestésico.'),
              const SizedBox(height: 12),
        FilledButton(
          onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
            builder: (_) => ClinicalScreen(
              repository: clinical!,
              forms: forms!,
              member: auth!.active!,
              patientId: model.activityPatientId,
              personalDoses: personalDoses,
              prescribing: prescribing,
              referenceLibrary: referenceLibrary,
              initialTarget: target,
            ),
          )),
          child: Text(emergency ? 'Seleccionar caso de urgencias' : 'Seleccionar caso anestésico'),
        ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const VetSectionHeader(title: 'Apartados del registro'),
        const Text('Disponibles después de seleccionar el caso. No son indicaciones ni protocolos automáticos.'),
        const SizedBox(height: 8),
        for (final category in categories)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: VetCard(
              accent: category.$4,
              glassPanel: true,
              child: Row(children: [
                VetIconBox(icon: category.$3, accent: category.$4),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(category.$1, style: Theme.of(context).textTheme.titleSmall),
                  Text(category.$2, style: Theme.of(context).textTheme.bodySmall),
                ])),
              ]),
            ),
          ),
        const SizedBox(height: 12),
        const VetSectionHeader(title: 'Consulta documental'),
        if (!emergency)
          VetCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const VetSectionHeader(title: 'Anestesia en geriátricos', icon: VetIcons.book, bareIcon: true, accent: VetColors.violet),
              const Text('Material de revisión y referencias. No equivale a un protocolo aprobado ni genera recomendaciones automáticas.'),
              VetSurfaceAction(label: 'Consultar revisión geriátrica', icon: VetIcons.arrowForward,
                accent: VetColors.violet, onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
                  builder: (_) => Scaffold(appBar: AppBar(title: const Text('Revisión geriátrica')),
                    body: const SingleChildScrollView(padding: EdgeInsets.all(16),child: GeriatricAnesthesiaReview())),
                ))),
            ]),
          ),
        if (allowed('Protocolos de la clínica')) ...[
          const SizedBox(height: 12),
          VetCard(

            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              VetSectionHeader(title: 'Protocolos de la clínica', icon: VetIcons.documentCheck, bareIcon: true, accent: VetColors.turquoise),
              const Text('Consulta las versiones existentes según tu acceso. Los borradores no se consideran aprobados.'),
              VetSurfaceAction(label: 'Abrir biblioteca de protocolos', icon: VetIcons.arrowForward,
                accent: VetColors.mint, onPressed: () => model.navigate('Protocolos de la clínica')),
            ]),
          ),
        ],
      ],
    );
  }

  /// Hospitalización con sus guardas (repositorios, rol, conexión), usada
  /// tanto por la ruta del armazón como por el atajo de Ajustes: así el
  /// atajo abre el apartado ya desarrollado y al volver se regresa a
  /// Ajustes, en vez de sustituir la pantalla.
  Widget _hospitalSection(BuildContext context) {
    if (hospital == null ||
        patients == null ||
        hospitalAlerts == null ||
        auth?.active == null) {
      return const Text(
        'Conecta tu cuenta y clínica para abrir hospitalización.',
      );
    }
    if (![
      ClinicRole.admin,
      ClinicRole.mvz,
      ClinicRole.auxiliar,
    ].contains(auth!.active!.role)) {
      return const Text(
        'Hospitalización requiere acceso clínico de MVZ, admin o auxiliar.',
      );
    }
    if (auth!.offline) {
      return const Text(
        'Reconecta para consultar o registrar tratamientos. Los avisos locales ya programados pueden continuar; comprueba el estado actual antes de administrar.',
      );
    }
    return HospitalScreen(
      key: ValueKey(
        '${auth!.active!.userId}:${auth!.active!.clinicId}:${auth!.active!.role.name}',
      ),
      initialPatientId: model.activityPatientId,
      initialInstructions: model.activityInstructions,
      initialStayId: model.activityStayId,
      draftStore: clinicRegisterDrafts == null ? null : HospitalDraftStore(clinicRegisterDrafts!, auth!.active!),
      monitoringEnabled: const bool.fromEnvironment(
        'HOSPITAL_MONITORING_ENABLED',
        defaultValue: false,
      ),
      repository: hospital!,
      patients: patients!,
      member: auth!.active!,
      alerts: hospitalAlerts!,
      pushService: hospitalPushService,
      clinical: clinical,
      contextIsCurrent: hospitalWeightContext,
      sessionChanges: auth,
      onCalculateWeight: serverAllowed('Cálculo rápido')
          ? (weight, validate) =>
                hospitalWeightCalculation(context, weight, validate)
          : null,
      onRecordMedication:
          prescribing != null && clinical != null && forms != null
          ? (task) async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Registrar medicación')),
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: PrescribingScreen(
                        identity: identity,
                        repository: prescribing!,
                        clinical: clinical!,
                        forms: forms!,
                        member: auth!.active!,
                        initialCase: task.clinicalCaseId,
                        initialTask: task.id,
                      ),
                    ),
                  ),
                ),
              );
            }
          : null,
    );
  }

  bool get canOpenMedicationRegister =>
      prescribing != null &&
      clinical != null &&
      forms != null &&
      auth?.signedIn == true &&
      auth?.offline == false &&
      const [ClinicRole.admin, ClinicRole.mvz].contains(auth?.active?.role) &&
      allowed('Pacientes') &&
      allowed('Receta');

  Future<void> openPatientMedicationRegister(
    BuildContext context,
    ClinicMembership member,
    VetPatient patient,
  ) async {
    final session = auth;
    bool current() =>
        canOpenMedicationRegister &&
        session?.signedIn == true &&
        session?.offline == false &&
        session?.repository.userId == member.userId &&
        session?.active?.userId == member.userId &&
        session?.active?.clinicId == member.clinicId &&
        session?.active?.role == member.role &&
        patient.clinicId == member.clinicId;

    if (session == null || !current() || !context.mounted) return;
    ModuleAccess? refreshed = moduleAccess;
    if (moduleAccessRepository case final source?) {
      try {
        refreshed = ModuleAccess.read(await source.workspace(member.clinicId));
      } catch (_) {
        return;
      }
    }
    if (!context.mounted ||
        !current() ||
        !navigationAllowed('Pacientes', member, refreshed) ||
        !navigationAllowed('Receta', member, refreshed)) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Registro de medicación')),
          body: ListenableBuilder(
            listenable: session,
            builder: (_, _) => !current()
                ? const Center(
                    child: Text('La sesión cambió. Vuelve al expediente.'),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: PrescribingScreen(
                      identity: identity,
                      repository: prescribing!,
                      clinical: clinical!,
                      forms: forms!,
                      member: member,
                      patientId: patient.id,
                      openFromPatientRecord: true,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// Recetas con sus guardas, igual que [_hospitalSection]: la ruta del
  /// armazón y el atajo de Ajustes comparten la misma construcción.
  Widget _prescriptionSection() {
    if (prescribing == null ||
        clinical == null ||
        forms == null ||
        auth?.active == null) {
      return const Text('Conecta tu cuenta y clínica para abrir recetas.');
    }
    if (auth!.offline) {
      return const Text(
        'Reconecta para consultar perfiles, recetas y medicamentos.',
      );
    }
    if (![
      ClinicRole.admin,
      ClinicRole.mvz,
      ClinicRole.auxiliar,
    ].contains(auth!.active!.role)) {
      return const Text('Este módulo requiere acceso clínico.');
    }
    return PrescribingScreen(
      identity: identity,
      repository: prescribing!,
      clinical: clinical!,
      forms: forms!,
      member: auth!.active!,
    );
  }

  List<Widget> settings(BuildContext context) {
    final theme = Theme.of(context);
    final usage = ProductUsageScope.maybeOf(context);
    return [
      const AssistantPreferences(),
      if (usage != null) ...[
        const SizedBox(height: 16),
        VetCard(
          child: ProductUsageConsentPanel(
            key: ObjectKey(usage),
            service: usage,
          ),
        ),
      ],
      if (canCustomizeDashboard) ...[
        const SizedBox(height: 16),
        VetCard(
          accent: VetColors.brandAqua,
          glassPanel: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ListTile(
            leading: const VetIconBox(
              icon: Icons.dashboard_customize_outlined,
              accent: VetColors.brandAqua,
              size: 36,
              softGlyphGlow: true,
            ),
            title: Text('Mi dashboard', style: theme.textTheme.titleMedium),
            subtitle: const Text('Ordena tus accesos de Inicio y favoritos.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openDashboardPreferences(context),
          ),
        ),
      ],
      const SizedBox(height: 16),
      VetCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const VetIconBox(
                  icon: VetIcons.palette,
                  accent: VetColors.lilac,
                  size: 36,
                  softGlyphGlow: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Estilo visual',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                glowChip(
                  ChoiceChip(
                    label: const Text('Clásico'),
                    selected: model.settings.visualStyle == 'standard',
                    onSelected: (_) =>
                        model.updateSettings(visualStyle: 'standard'),
                  ),
                ),
                glowChip(
                  ChoiceChip(
                    label: const Text('Neu · relieve suave'),
                    selected: model.settings.visualStyle == 'neu',
                    onSelected: (_) => model.updateSettings(visualStyle: 'neu'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Elige tu tema', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var index = 0; index < paletteNames.length; index++)
                  glowChip(
                    ChoiceChip(
                      showCheckmark: false,
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(paletteNames[index]),
                          if (model.settings.palette == index) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.check_rounded, size: 18),
                          ],
                        ],
                      ),
                      avatar: CircleAvatar(
                        backgroundColor: paletteColors[index],
                        radius: 8,
                      ),
                      selected: model.settings.palette == index,
                      onSelected: (_) => model.updateSettings(palette: index),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              borderRadius: neuDropdownRadius(context),
              isExpanded: true,
              initialValue: model.settings.brightness,
              key: ValueKey(model.settings.brightness),
              decoration: const InputDecoration(
                labelText: 'Apariencia',
                border: OutlineInputBorder(),
                prefixIcon: Icon(VetIcons.sun, size: 20),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'system',
                  child: Text('Seguir al dispositivo'),
                ),
                DropdownMenuItem(value: 'light', child: Text('Claro')),
                DropdownMenuItem(value: 'dark', child: Text('Oscuro')),
              ],
              onChanged: (value) {
                if (value != null) model.updateSettings(brightness: value);
              },
            ),
            if (model.saveError != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  context.ui(model.saveError!),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 20),
            UiLanguageSelector(onChanged: (value) =>
                model.updateSettings(language: value)),
            if (context.uiEnglish) const Text(uiEnglishScopeNotice),
          ],
        ),
      ),
      const SizedBox(height: 16),
      VetCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const VetIconBox(
                  icon: VetIcons.paw,
                  accent: VetColors.brandAqua,
                  size: 36,
                  softGlyphGlow: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Áreas de trabajo',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              experienceReady && experienceRepository != null ? 'Líneas de trabajo y apartados visibles para esta clínica.' : 'Preferencias de este dispositivo. Las líneas desactivadas se ocultan del menú y los selectores.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (experienceReady && experienceRepository != null && auth?.active != null) ...[
              Text('Configuración compartida de ${auth!.active!.clinicName}. Cambiar una línea no elimina sus registros.'),
              const SizedBox(height: 8),
              for (final branch in ClinicalBranch.values.where((b) => b.areaId != null))
                ListTile(contentPadding: EdgeInsets.zero,
                  leading: Icon(branchEnabled(branch) ? VetIcons.check : VetIcons.eyeOff),
                  title: Text(branch.label),
                  subtitle: Text(branchEnabled(branch) ? 'Activa' : 'Oculta')),
              OutlinedButton.icon(
                icon: const Icon(VetIcons.sliders),
                label: const Text('Configurar líneas y apartados'),
                onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
                  builder: (_) => ClinicExperienceScreen(member: auth!.active!,
                    initial: experience ?? ClinicExperience.defaults(), repository: experienceRepository!,
                    ready: experienceReady, onSaved: onExperienceSaved),
                )),
              ),
              Text(auth!.active!.role == ClinicRole.admin
                ? 'En Áreas de trabajo activa o desactiva las líneas. En Módulos y submódulos agrega o quita los accesos existentes.'
                : 'Puedes consultar las opciones; la administración de la clínica guarda los cambios.',
                style: theme.textTheme.bodySmall),
            ] else ...[
            for (final (id, label, description) in [
              ('small', 'Pequeñas especies', 'Perro, gato y clínica general.'),
              (
                'production',
                'Producción',
                'Aves, peces, bovinos, porcinos y equinos.',
              ),
              ('exotic', 'Exóticos y silvestres', 'Mamíferos, aves, reptiles y fauna silvestre.'),
            ])
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: model.settings.workAreas.contains(id),
                title: Text(label),
                subtitle: Text(description),
                onChanged: (value) {
                  final next = {...model.settings.workAreas};
                  if (value == true) {
                    next.add(id);
                  } else {
                    next.remove(id);
                  }
                  model.updateSettings(workAreas: next);
                },
              ),
            if (model.settings.workAreas.contains('production'))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: model.settings.includeAdmin,
                title: const Text('Incluir administración clínica'),
                subtitle: const Text(
                  'Caja, finanzas y productividad. Con pequeñas o exóticos ya va incluida.',
                ),
                onChanged: (value) =>
                    model.updateSettings(includeAdmin: value == true),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      VetCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const VetIconBox(
                  icon: VetIcons.userCircle,
                  accent: VetColors.brandSky,
                  size: 36,
                  softGlyphGlow: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cuenta y espacio',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (auth != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const AccentIcon(VetIcons.userCircle, size: 24),
                title: const Text('Mi cuenta y clínicas'),
                subtitle: const Text(
                  'Mi espacio personal, clínicas e invitaciones',
                ),
                trailing: const Icon(VetIcons.chevronRight, size: 18),
                onTap: () => openAccount(context),
              ),
            if (operations is CommissionRepository &&
                auth?.active != null &&
                auth?.offline != true) ...[
              if (_neu(context)) const SizedBox(height: 8) else const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const AccentIcon(VetIcons.coins, size: 24),
                title: const Text('Mis comisiones'),
                subtitle: const Text('Saldo, próximo pago e historial'),
                trailing: const Icon(VetIcons.chevronRight, size: 18),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Mis comisiones')),
                      body: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: CommissionPanel(
                          repository: operations as CommissionRepository,
                          member: auth!.active!,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (auth?.active != null) ...[
              if (_neu(context)) const SizedBox(height: 8) else const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const AccentIcon(VetIcons.sliders, size: 24),
                title: const Text('Perfil, módulos y flujos de la clínica'),
                subtitle: Text(
                  !experienceReady
                      ? 'Configuración compartida aún no disponible en el servidor.'
                      : auth?.active?.role == ClinicRole.admin
                      ? 'Elige secciones, submódulos, procesos y proveedor IA predeterminado.'
                      : 'Solo la administración puede modificar estas preferencias.',
                ),
                trailing: const Icon(VetIcons.chevronRight, size: 18),
                onTap: experienceRepository == null || !experienceReady
                    ? null
                    : () async {
                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ClinicExperienceScreen(
                              member: auth!.active!,
                              initial:
                                  experience ?? ClinicExperience.defaults(),
                              repository: experienceRepository!,
                              ready: experienceReady,
                              onSaved: onExperienceSaved,
                            ),
                          ),
                        );
                      },
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      VetCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const VetIconBox(
                  icon: VetIcons.grid,
                  accent: VetColors.violet,
                  size: 36,
                  softGlyphGlow: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Configura tus herramientas',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Accesos rápidos a la configuración de cada apartado clínico y operativo.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            for (final option in <(String, String, String)>[
              (
                'Perfil profesional, firma y permisos',
                'Revisa tus datos antes de emitir documentos.',
                'Receta',
              ),
              (
                'Membrete y plantillas',
                'Logo, versiones y formatos de tu clínica.',
                'Formatos',
              ),
              (
                'Avisos de hospitalización',
                'Activa y revisa permisos en la hoja de tratamientos.',
                'Hospitalización',
              ),
              (
                'Inventario, ventas y pagos de clientes',
                'Productos, caja y referencias de cobro.',
                'Inventario',
              ),
              (
                'Proveedor de IA y privacidad',
                'Claves, modelos y uso de contexto.',
                'Asistente IA',
              ),
              (
                'Plan y pagos de VetDosis',
                'Suscripción y beneficios de tu espacio.',
                'Planes',
              ),
              (
                'Exportación y respaldo',
                'Consulta límites y genera tus archivos.',
                'Respaldo',
              ),
              (
                'Ayuda y contacto',
                'Reportes, archivos y seguimiento.',
                'Ayuda y soporte',
              ),
              (
                'Primeros pasos',
                'Retoma la guía de configuración.',
                'Inicio guiado',
              ),
            ])
              if (allowed(option.$3)) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: sectionAccent(option.$3).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      sectionIcon(option.$3),
                      color: sectionAccent(option.$3),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    option.$1,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(option.$2),
                  trailing: const Icon(VetIcons.chevronRight, size: 18),
                  onTap: () {
                    if (option.$1 == 'Proveedor de IA y privacidad') {
                      if (ai == null ||
                          auth?.active == null ||
                          auth?.offline == true) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'La configuración de IA requiere cuenta y conexión.',
                            ),
                          ),
                        );
                        return;
                      }
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: const Text('Proveedores de IA'),
                            ),
                            body: SafeArea(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(16),
                                child: AiScreen(
                                  repository: ai!,
                                  member: auth!.active!,
                                  configurationOnly: true,
                                  preferredProvider:
                                      experience?.defaultAiProvider,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    } else if (option.$3 == 'Receta' ||
                        option.$3 == 'Hospitalización') {
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (routeContext) => Scaffold(
                            appBar: AppBar(
                              title: Text(
                                option.$3 == 'Receta'
                                    ? 'Recetas'
                                    : 'Hospitalización',
                              ),
                            ),
                            body: option.$3 == 'Receta'
                                ? _prescriptionSection()
                                : _hospitalSection(routeContext),
                          ),
                        ),
                      );
                    } else {
                      model.navigate(option.$3);
                    }
                  },
                ),
                if (_neu(context)) const SizedBox(height: 8) else const Divider(height: 1),
              ],
          ],
        ),
      ),
      if (serverAllowed('Hospitalización')) ...[
        const SizedBox(height: 16),
        VetCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const VetIconBox(
                    icon: VetIcons.bell,
                    accent: VetColors.pink,
                    size: 36,
                    softGlyphGlow: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Alertas y recordatorios',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AlertPreferencesPanel(alerts: hospitalAlerts),
            ],
          ),
        ),
      ],
      const SizedBox(height: 20),
      const AppVersionLabel(),
    ];
  }

  List<Widget> pending(BuildContext context) => [
    Text(model.screen, style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: 24),
    const SoftPanel(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('Este módulo está pendiente de implementar.'),
      ),
    ),
    const SizedBox(height: 24),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        onPressed: () => model.navigate('Inicio'),
        icon: const Icon(VetIcons.home),
        label: const Text('Volver al inicio'),
      ),
    ),
  ];
}

/// Tarjeta con relieve suave, el envoltorio habitual de los bloques de
/// contenido fuera de las calculadoras.
class SoftPanel extends StatelessWidget {
  const SoftPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final surface = dark ? VetColors.darkSurface : VetColors.surface;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [VetColors.darkRaised, VetColors.darkCanvas]
              : const [Color(0xFFFFFFFF), Color(0xFFF1F6FA)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: dark ? VetColors.darkBorder : const Color(0xFFE4EDF3),
        ),
        // El par del sistema. Ver la nota de clinical_vitals_screen: estos
        // eran los valores duros de antes del relieve suave.
        boxShadow: neuShadows(dark, depth: 1.2),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primary.withValues(alpha: dark ? 0.035 : 0.025),
            theme.colorScheme.secondary.withValues(alpha: dark ? 0.025 : 0.018),
            surface.withValues(alpha: 0),
          ],
        ),
      ),
      child: child,
    );
  }
}

class _ModuleSearch extends StatefulWidget {
  const _ModuleSearch({
    required this.member,
    required this.moduleAccess,
    required this.experience,
    required this.onNavigate,
  });
  final ClinicMembership? member;
  final ModuleAccess? moduleAccess;
  final ClinicExperience? experience;
  final ValueChanged<String> onNavigate;
  @override
  State<_ModuleSearch> createState() => _ModuleSearchState();
}

class _ModuleSearchState extends State<_ModuleSearch> {
  String query = '';
  static const pages = [
    'Modo revisión',
    'Más',
    'Cálculos',
    'Producción y grandes especies',
    'Exóticos',
    'Servicios',
    'Proveedores',
    'Agenda telefónica',
    'Promociones',
    'Productividad y semana',
    'Agenda',
    'Pacientes',
    'Hospitalización',
    'Inventario',
    'Caja',
    'Planeación financiera',
    'Receta',
    'Formatos',
    'Cálculo rápido',
    'Consulta rápida de dosis',
    'Dosis por principio activo',
    'Vademécum',
    'Operaciones de dosis',
    'Cálculos clínicos',
    'Estadísticas',
    'Escanear producto',
    'Equipo y avisos',
    'Anuncios y avisos',
    'Pendientes del equipo',
    'Asistente IA',
    'Ayuda y soporte',
    'Información de la app',
    'Ajustes',
    'Respaldo',
  ];
  String normalize(String value) => value
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');
  @override
  Widget build(BuildContext context) {
    final results = pages
        .where(
          (p) =>
              navigationAllowed(p, widget.member, widget.moduleAccess) &&
              (widget.experience?.visible(p) ?? true) &&
              normalize(p).contains(normalize(query.trim())),
        )
        .toList();
    return Column(
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(VetIcons.search, color: VetColors.muted),
            labelText: 'Buscar apartados y herramientas',
          ),
          onChanged: (value) => setState(() => query = value),
        ),
        if (query.trim().isNotEmpty) ...[
          if (results.isEmpty)
            const ListTile(title: Text('No hay apartados con ese nombre.')),
          for (final page in results)
            ListTile(
              leading: Icon(sectionIcon(page)),
              title: Text(page),
              onTap: () => widget.onNavigate(page),
            ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}
