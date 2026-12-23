import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/auth_repository.dart';
import '../domain/clinic_setup.dart';
import '../domain/personal_profile.dart';
import '../domain/clinic_membership.dart';
import '../../offline/domain/offline_models.dart';

class AuthViewModel extends ChangeNotifier {
  AuthViewModel(
    this.repository, {
    this.googleEnabled = false,
    this.clinicSetup,
    this.cache,
    this.syncStore,
    this.refreshInterval,
    this.onVerifiedAccess,
    this.onBeforeSignOut,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;
  final AccessCache? cache;
  final SyncStore? syncStore;
  final Duration? refreshInterval;
  final Future<void> Function(List<ClinicMembership>)? onVerifiedAccess;
  final Future<void> Function(String userId)? onBeforeSignOut;
  final DateTime Function() now;
  Timer? _refreshTimer;
  String? _lastUserId;
  bool offline = false;
  final bool googleEnabled;
  final ClinicSetup? clinicSetup;

  Future<void> registerClinic(
    ClinicDetails details,
    PersonalProfile profile,
    void Function(List<String>) report,
  ) => _run(() async {
    final setup = clinicSetup!;
    bool sameUser() => !_disposed && repository.userId == profile.userId;
    if (!sameUser() || memberships.isNotEmpty) return;
    final id = await setup.create(details.clinic);
    final pending = await setup.configure(id, details, profile, sameUser);
    if (!sameUser()) return;
    report(pending);
    await refresh();
  });
  final AuthRepository repository;
  StreamSubscription<void>? _subscription;
  List<ClinicMembership> memberships = [];
  ClinicMembership? active;
  bool busy = false;
  bool loadingMemberships = true;
  String? error;
  String? message;
  String? invitation;
  bool _disposed = false;
  int _revision = 0;
  int _clinicSelectionRevision = 0;
  final Map<String, bool> _workspaceManagers = {};
  int get accessRevision => _revision;
  bool get signedIn => repository.userId != null;
  bool canManageWorkspace(String clinicId) =>
      _workspaceManagers[clinicId] == true;
  bool get canManageActiveWorkspace =>
      active != null && canManageWorkspace(active!.clinicId);
  Future<void> start() async {
    // Un evento de sesion (renovacion de token, retorno desde segundo plano)
    // no debe vaciar la sesion activa: `refresh()` sin `background` pone
    // `active = null` y el armazon entero se sustituye por la pantalla de
    // acceso, con lo que se pierde el apartado y su desplazamiento.
    _subscription = repository.changes.listen((_) => refresh(background: true));
    await refresh();
    if (refreshInterval != null) {
      _refreshTimer = Timer.periodic(refreshInterval!, (_) {
        if (signedIn && !busy && !loadingMemberships) refresh(background: true);
      });
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh({bool background = false}) async {
    final revision = ++_revision;
    final userId = repository.userId;
    final previousUser = _lastUserId;
    _lastUserId = userId;
    final previousClinic = active?.clinicId;
    final selectionRevision = _clinicSelectionRevision;
    if (!background || userId != previousUser) {
      active = null;
      memberships = [];
      loadingMemberships = true;
    }
    invitation = null;
    error = null;
    _notify();
    try {
      if (previousUser != null && previousUser != userId) {
        await cache?.clearAccess(previousUser);
      }
      final result = await repository.memberships();
      if (_disposed || revision != _revision || userId != repository.userId) {
        return;
      }
      if (userId != null) {
        final snapshot = MembershipSnapshot(userId, result, now().toUtc());
        try {
          await cache?.writeAccess(snapshot);
        } catch (_) {
          message = 'No se pudo guardar el acceso para usarlo sin conexión.';
        }
      }
      if (_disposed || revision != _revision || userId != repository.userId) {
        return;
      }
      offline = false;
      memberships = result;
      _workspaceManagers.clear();
      if (repository is TeamRepository) {
        final team = repository as TeamRepository;
        for (final member in result) {
          if (member.isPersonal) {
            _workspaceManagers[member.clinicId] = true;
            continue;
          }
          try {
            final explicit = await team.canManageWorkspace(member.clinicId);
            if (_disposed ||
                revision != _revision ||
                userId != repository.userId) {
              return;
            }
            // Legacy compatibility exists only while the explicit RPC is absent.
            _workspaceManagers[member.clinicId] =
                explicit ?? member.role == ClinicRole.admin;
          } catch (_) {
            _workspaceManagers[member.clinicId] = false;
          }
        }
      }
      final selectedClinic = selectionRevision == _clinicSelectionRevision
          ? previousClinic
          : active?.clinicId;
      active =
          result.where((m) => m.clinicId == selectedClinic).firstOrNull ??
          result.firstOrNull;
      try {
        await onVerifiedAccess?.call(result);
      } catch (_) {
        message =
            'La sincronización sigue pendiente. Tus cambios permanecen guardados.';
      }
    } on NetworkUnavailable {
      if (_disposed || revision != _revision || userId != repository.userId) {
        return;
      }
      MembershipSnapshot? snapshot;
      try {
        if (userId != null) snapshot = await cache?.readAccess(userId);
      } catch (_) {}
      if (_disposed || revision != _revision || userId != repository.userId) {
        return;
      }
      if (snapshot != null &&
          snapshot.userId == userId &&
          snapshot.validAt(now(), const Duration(hours: 24))) {
        memberships = snapshot.members;
        _workspaceManagers.clear();
        active =
            memberships
                .where((m) => m.clinicId == previousClinic)
                .firstOrNull ??
            memberships.firstOrNull;
        offline = true;
      } else {
        active = null;
        memberships = [];
        error =
            'Conéctate para verificar tu acceso. No hay una membresía guardada vigente.';
      }
    } catch (_) {
      if (_disposed || revision != _revision || userId != repository.userId) {
        return;
      }
      active = null;
      memberships = [];
      _workspaceManagers.clear();
      if (userId != null) {
        try {
          await cache?.clearAccess(userId);
        } catch (_) {}
      }
      error =
          'No se pudo verificar tu acceso. Revisa la conexión e intenta de nuevo.';
    }
    if (_disposed || revision != _revision) return;
    loadingMemberships = false;
    _notify();
  }

  void selectClinic(ClinicMembership membership) {
    if (!memberships.contains(membership)) return;
    active = membership;
    _clinicSelectionRevision++;
    invitation = null;
    _notify();
  }

  String _diagnosticCategory(Object exception) {
    if (exception is AuthRetryableFetchException) {
      return 'network_error';
    }
    if (exception is AuthApiException && exception.statusCode == '401') {
      return 'auth_invalid_api_key';
    }
    if (exception is AuthException) {
      switch (exception.code) {
        case 'invalid_credentials':
        case 'invalid_login_credentials':
          return 'auth_invalid_credentials';
        case 'email_not_confirmed':
          return 'auth_email_not_confirmed';
        case 'user_banned':
          return 'auth_account_unavailable';
        case 'over_request_rate_limit':
        case 'over_email_send_rate_limit':
          return 'auth_rate_limited';
        default:
          return 'auth_service_error';
      }
    }
    if (exception is SocketException ||
        exception is TimeoutException ||
        exception is HttpException) {
      return 'network_error';
    }
    return 'unexpected_error';
  }

  String _safeErrorMessage(Object exception) {
    switch (_diagnosticCategory(exception)) {
      case 'auth_invalid_credentials':
        return 'El correo o la contraseña no son correctos.';
      case 'auth_email_not_confirmed':
        return 'Confirma tu correo electrónico antes de iniciar sesión.';
      case 'auth_account_unavailable':
        return 'Esta cuenta no puede iniciar sesión. Contacta al soporte.';
      case 'auth_rate_limited':
        return 'Hay demasiados intentos. Espera unos minutos e inténtalo de nuevo.';
      case 'auth_invalid_api_key':
        return 'La app no está bien conectada con el servidor (clave de acceso inválida). Vuelve a compilar la APK con la clave correcta.';
      case 'network_error':
        return 'No se pudo conectar con el servicio. Revisa tu conexión e inténtalo de nuevo.';
      case 'auth_service_error':
        return 'El servicio de acceso devolvió un error. Inténtalo más tarde.';
      default:
        return 'No se pudo completar la operación. Verifica los datos y la conexión.';
    }
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool requireOnline = true,
  }) async {
    if (requireOnline && offline) {
      error = 'Conéctate para gestionar cuentas, clínicas o invitaciones.';
      _notify();
      return;
    }
    if (busy) return;
    busy = true;
    error = null;
    message = null;
    invitation = null;
    _notify();
    try {
      await action();
    } on PendingChanges {
      error =
          'Hay cambios pendientes de sincronizar o revisar. Conéctate antes de cerrar sesión.';
    } catch (exception) {
      final category = _diagnosticCategory(exception);
      // Log only an allowlisted category. Never log credentials, email, tokens,
      // raw server messages, or stack traces from authentication failures.
      debugPrint('[vetdosis-auth] failure=$category');
      error = _safeErrorMessage(exception);
    } finally {
      busy = false;
      _notify();
    }
  }

  bool get recoveryAvailable => repository is PasswordRecoveryRepository;
  bool get recoveringPassword =>
      recoveryAvailable &&
      (repository as PasswordRecoveryRepository).recoveringPassword;
  Future<void> requestPasswordRecovery(String email) => _run(() async {
    if (!recoveryAvailable ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.trim())) {
      throw const FormatException('invalid_email');
    }
    await (repository as PasswordRecoveryRepository).requestPasswordRecovery(
      email.trim(),
    );
    message =
        'Si existe una cuenta con ese correo, recibirás un enlace para cambiar la contraseña.';
  });
  Future<void> completePasswordRecovery(String password) => _run(() async {
    if (!recoveringPassword || password.length < 8) {
      throw const FormatException('invalid_recovery');
    }
    await (repository as PasswordRecoveryRepository).completePasswordRecovery(
      password,
    );
    await refresh();
    message = 'Contraseña actualizada.';
  });

  Future<void> signIn(String email, String password) => _run(() async {
    await repository.signIn(email, password);
    await refresh();
  });
  Future<bool> register(String email, String password, {String? referral}) async {
    var submitted = false;
    await _run(() async {
      await repository.register(email, password, referral: referral);
      submitted = true;
      message =
          'Revisa tu correo para confirmar la cuenta antes de ingresar.';
    });
    return submitted;
  }
  Future<void> googleSignIn() => _run(repository.googleSignIn);
  bool get personalAvailable => repository is PersonalWorkspaceRepository;
  Future<void> createPersonalWorkspace() => _run(() async {
    await (repository as PersonalWorkspaceRepository).createPersonalWorkspace();
    await refresh();
    active = memberships.where((m) => m.isPersonal).firstOrNull ?? active;
    _notify();
  });
  Future<void> createClinic(String name) => _run(() async {
    await repository.createClinic(name);
    await refresh();
  });
  Future<void> joinClinic(String token) => _run(() async {
    await repository.joinClinic(token);
    await refresh();
  });
  Future<void> invite(String email, ClinicRole role) => _run(() async {
    final member = active;
    if (member == null || !canManageWorkspace(member.clinicId)) {
      throw StateError('workspace_manage_required');
    }
    final revision = _revision;
    final code = await repository.invite(member.clinicId, email, role);
    if (!_disposed && revision == _revision && active == member) {
      invitation = code;
    }
  });
  Future<void> signOut() => _run(() async {
    final userId = repository.userId;
    if (userId != null && (await syncStore?.pendingForUser(userId) ?? 0) > 0) {
      throw const PendingChanges();
    }
    if (userId != null) {
      await onBeforeSignOut?.call(userId);
    }
    try {
      await repository.signOut();
    } catch (_) {
      if (repository.userId != null) rethrow;
    }
    if (userId != null) {
      await cache?.clearAccess(userId);
      await syncStore?.purgeUser(userId);
    }
    await refresh();
  }, requireOnline: false);
  @override
  void dispose() {
    _disposed = true;
    _revision++;
    _subscription?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }
}
