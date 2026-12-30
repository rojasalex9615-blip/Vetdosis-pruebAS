import '../../../core/widgets/workspace_panel.dart';
import '../../../core/widgets/brand_progress.dart';
import 'clinic_setup_card.dart';
import 'team_duty_screen.dart';
import '../domain/personal_profile_repository.dart';
import 'profile_screen.dart';
import 'messages_screen.dart';
import '../domain/team_message.dart';
import '../../../core/widgets/brand_gradient.dart';
import '../../../core/localization/ui_copy.dart';
import '../../../core/domain/portal_continuation.dart';
import '../../../core/widgets/neu_identity.dart';
import '../../../core/widgets/google_mark.dart';
import '../../legal/presentation/legal_links.dart';
import '../../permissions/domain/permission_repository.dart';
import '../../permissions/presentation/permission_screen.dart';
import '../domain/auth_repository.dart';
import 'team_screen.dart';
import 'package:flutter/material.dart';
import '../domain/clinic_membership.dart';
import 'auth_view_model.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.model,
    this.configured = true,
    this.initialRegister = false,
    this.onLanguageChanged,
  });
  final AuthViewModel? model;
  final bool configured;
  final bool initialRegister;
  final ValueChanged<String>? onLanguageChanged;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _clinic = TextEditingController();
  final _code = TextEditingController();
  final _referral = TextEditingController();
  final _form = GlobalKey<FormState>();
  late bool _register = widget.initialRegister;
  bool _reset = false;
  bool _showPassword = false;
  @override
  void dispose() {
    for (final field in [_email, _password, _clinic, _code, _referral]) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    Future<void> submitAccess() async {
      if (model == null ||
          model.busy ||
          _form.currentState?.validate() != true) {
        return;
      }
      if (_reset) {
        model.requestPasswordRecovery(_email.text);
      } else if (_register) {
        final submitted = await model.register(
          _email.text,
          _password.text,
          referral: _referral.text,
        );
        if (submitted &&
            mounted &&
            context.mounted &&
            !model.signedIn &&
            model.error == null) {
          final english = context.uiEnglish;
          FocusScope.of(context).unfocus();
          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (dialogContext) => AlertDialog(
              key: const Key('registration_confirmation_notice'),
              icon: const Icon(VetIcons.mail),
              title: Text(english ? 'Check your email' : 'Revisa tu correo'),
              content: Text(
                english
                    ? 'Check your email to confirm the account before signing in. If you do not see the email, check your spam folder.'
                    : 'Revisa tu correo para confirmar la cuenta antes de ingresar. Si no encuentras el mensaje, revisa la carpeta de correo no deseado.',
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(english ? 'Got it' : 'Entendido'),
                ),
              ],
            ),
          );
          if (!mounted || !context.mounted || model.signedIn) return;
          await openPortalContinuation(
            PortalContinuation.registration,
            language: english ? 'en' : 'es',
          );
        }
      } else {
        model.signIn(_email.text, _password.text);
      }
    }

    // Sin sesion, la pantalla sigue la referencia de «Iniciar sesion»: velo
    // de marca al fondo, titulo centrado y campos con su icono.
    final veiled = AccessBackdrop.appliesTo(context);
    final entering = model?.signedIn != true;
    return AccessBackdrop(
      child: Scaffold(
        backgroundColor: veiled ? Colors.transparent : null,
        appBar: veiled && !Navigator.canPop(context)
            ? null
            : AppBar(
                // Con el velo de acceso la marca ya va en el bloque central: repetirla
                // en la barra duplicaba «VetDosis Pro» y robaba alto a la pantalla.
                title: veiled ? null : const Text('VetDosis Pro'),
                backgroundColor: veiled ? Colors.transparent : null,
                scrolledUnderElevation: veiled ? 0 : null,
              ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                shrinkWrap: veiled && entering,
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                children: [
                  if (widget.onLanguageChanged != null)
                    UiLanguageSelector(onChanged: widget.onLanguageChanged!),
                  if (context.uiEnglish)
                    const Text(uiEnglishScopeNotice, textAlign: TextAlign.center),
                  const VetDosisBrand(large: true),
                  const SizedBox(height: 10),
                  Text(
                    _reset || model?.recoveringPassword == true
                        ? context.ui('Recuperar acceso')
                        : model?.signedIn == true
                        ? context.ui('Tu clínica')
                        : _register
                        ? context.ui('Registro de usuario')
                        : context.ui('Inicio de sesión'),
                    textAlign: veiled && entering ? TextAlign.center : null,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _reset || model?.recoveringPassword == true
                        ? context.ui('Escribe tu correo y te enviaremos un enlace.')
                        : model?.signedIn == true
                        ? context.ui('Elige cómo empezar en VetDosis.')
                        : _register
                        ? context.ui('Crea tu cuenta para empezar a usar VetDosis Pro.')
                        : context.ui('Ingresa tu correo y contraseña'),
                    maxLines: context.uiEnglish ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: veiled && entering ? TextAlign.center : null,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (!widget.configured) ...[
                    Text(
                      context.ui('El acceso estará disponible cuando conectemos tu clínica.'),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      context.ui('Conexión pendiente. Tus datos aún no se envían a ningún servidor.'),
                    ),
                  ] else if (model!.recoveringPassword) ...[
                    Text(context.ui('Elige una nueva contraseña.')),
                    Form(
                      key: _form,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _password,
                            obscureText: true,
                            enabled: !model.busy,
                            autofillHints: const [AutofillHints.newPassword],
                            decoration: InputDecoration(
                              labelText: context.ui('Nueva contraseña'),
                            ),
                            validator: (value) => (value?.length ?? 0) >= 8
                                ? null
                                : context.ui('Usa al menos 8 caracteres'),
                          ),
                          TextFormField(
                            obscureText: true,
                            enabled: !model.busy,
                            decoration: InputDecoration(
                              labelText: context.ui('Confirma la contraseña'),
                            ),
                            validator: (value) => value == _password.text
                                ? null
                                : context.ui('Las contraseñas no coinciden'),
                          ),
                          if (_register) ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _referral,
                              enabled: !model.busy,
                              decoration: InputDecoration(
                                labelText: context.ui('¿Cómo encontró la app? (opcional)'),
                                prefixIcon: const Icon(VetIcons.search),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    NeuPrimaryButton(
                      onPressed: model.busy
                          ? null
                          : () {
                              if (_form.currentState!.validate()) {
                                model.completePasswordRecovery(_password.text);
                              }
                            },
                      child: Text(context.ui('Actualizar contraseña')),
                    ),
                    TextButton(
                      onPressed: model.busy ? null : model.signOut,
                      child: Text(context.ui('Cancelar y cerrar sesión')),
                    ),
                  ] else if (model.loadingMemberships) ...[
                    const Center(child: PawProgress()),
                  ] else if (!model.signedIn) ...[
                    // En acceso, el subtítulo de arriba ya dice lo mismo. La
                    // segunda línea solo hace falta en el estilo clásico.
                    if (!veiled) ...[
                      Text(
                        context.ui('Ingresa con tu cuenta para acceder a las clínicas de tu equipo.'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).hintColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Form(
                      key: _form,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _email,
                            textInputAction: _reset
                                ? TextInputAction.done
                                : TextInputAction.next,
                            onFieldSubmitted: _reset
                                ? (_) => submitAccess()
                                : null,
                            autocorrect: false,
                            enableSuggestions: false,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: InputDecoration(
                              labelText: context.ui('Correo electrónico'),
                              floatingLabelBehavior: FloatingLabelBehavior.always,
                              hintText: context.ui('nombre@correo.com'),
                              prefixIcon: const Icon(VetIcons.mail),
                            ),
                            validator: (value) =>
                                value != null &&
                                    RegExp(
                                      r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                    ).hasMatch(value.trim())
                                ? null
                                : context.ui('Ingresa un correo válido'),
                          ),
                          const SizedBox(height: 12),
                          if (!_reset)
                            TextFormField(
                              controller: _password,
                              obscureText: !_showPassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => submitAccess(),
                              autocorrect: false,
                              enableSuggestions: false,
                              autofillHints: [
                                _register
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              decoration: InputDecoration(
                                labelText: context.ui('Contraseña'),
                                floatingLabelBehavior: FloatingLabelBehavior.always,
                                hintText: context.ui(_register
                                    ? 'Mínimo 8 caracteres'
                                    : 'Tu contraseña'),
                                prefixIcon: const Icon(VetIcons.lock),
                                suffixIcon: IconButton(
                                  tooltip: _showPassword
                                      ? context.ui('Ocultar contraseña')
                                      : context.ui('Mostrar contraseña'),
                                  onPressed: () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                                  icon: Icon(
                                    _showPassword
                                        ? VetIcons.eye
                                        : VetIcons.eyeOff,
                                  ),
                                ),
                              ),
                              validator: (value) =>
                                  (value?.length ?? 0) >= (_register ? 8 : 1)
                                  ? null
                                  : context.ui('Revisa la contraseña (mínimo 8 caracteres al registrarte)'),
                            ),
                        ],
                      ),
                    ),
                    if (!_reset && model.recoveryAvailable)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: model.busy
                              ? null
                              : () => setState(() {
                                  _reset = true;
                                  _register = false;
                                  _password.clear();
                                }),
                          child: Text(context.ui('Olvidé mi contraseña')),
                        ),
                      )
                    else
                      const SizedBox(height: 18),
                    FilledButton(
                      onPressed: model.busy ? null : submitAccess,
                      style: veiled
                          ? FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            )
                          : null,
                      child: Text(
                        _reset
                            ? context.ui('Enviar enlace de recuperación')
                            : _register
                            ? context.ui('Crear cuenta')
                            : context.ui('Ingresar'),
                      ),
                    ),
                    if (!_reset && model.googleEnabled) ...[
                      const SizedBox(height: 14),
                      if (!veiled) ...[
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Text(context.ui('O ingresa con')),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                      OutlinedButton(
                        onPressed: model.busy ? null : model.googleSignIn,
                        // En Neu el acceso con Google va en placa oscura, como
                        // en la referencia: es el unico boton de la pantalla
                        // que no es de la marca y asi no compite con «Ingresar».
                        style: veiled
                            ? OutlinedButton.styleFrom(
                                backgroundBuilder: plainButtonLayer,
                                minimumSize: const Size(0, 48),
                                backgroundColor: const Color(0xFF111119),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: const Color(
                                  0x662B2B31,
                                ),
                                side: BorderSide.none,
                              )
                            : null,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const GoogleMark(size: 18),
                            const SizedBox(width: 10),
                            Flexible(child: Text(context.ui('Continuar con Google'))),
                          ],
                        ),
                      ),
                    ],
                    TextButton(
                      onPressed: model.busy
                          ? null
                          : () => setState(() {
                              if (_reset) {
                                _reset = false;
                              } else {
                                _register = !_register;
                              }
                              _password.clear();
                            }),
                      child: Text(
                        _reset
                            ? context.ui('Volver al ingreso')
                            : _register
                            ? context.ui('Ya tengo cuenta')
                            : context.ui('Crear una cuenta'),
                      ),
                    ),
                    const LegalSmallPrint(preLogin: true),
                  ] else ...[
                    if (model.error == null) ...[
                      if (model.personalAvailable)
                        FilledButton.icon(
                          onPressed: model.busy
                              ? null
                              : model.createPersonalWorkspace,
                          icon: const Icon(VetIcons.user),
                          label: Text(context.ui('Usar mi área de trabajo personal')),
                        ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(context.ui('Tengo un código de invitación')),
                        children: [
                          TextField(
                            controller: _code,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: context.ui('Código de invitación'),
                            ),
                          ),
                          OutlinedButton(
                            onPressed: model.busy
                                ? null
                                : () {
                                    if (_code.text.trim().isNotEmpty) {
                                      model.joinClinic(_code.text);
                                    }
                                  },
                            child: Text(context.ui('Unirme a una clínica')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (model.clinicSetup != null &&
                          model.repository.userId != null)
                        ClinicSetupCard(
                          key: ValueKey(model.repository.userId),
                          userId: model.repository.userId!,
                          setup: model.clinicSetup!,
                          busy: model.busy,
                          submit: model.registerClinic,
                        )
                      else ...[
                        TextField(
                          controller: _clinic,
                          decoration: InputDecoration(
                            labelText: context.ui('Nombre de la nueva clínica'),
                          ),
                        ),
                        FilledButton(
                          onPressed: model.busy
                              ? null
                              : () {
                                  if (_clinic.text.trim().length >= 2 &&
                                      _clinic.text.trim().length <= 120) {
                                    model.createClinic(_clinic.text);
                                  }
                                },
                          child: Text(context.ui('Crear clínica')),
                        ),
                      ],
                    ],
                    TextButton(
                      onPressed: model.busy ? null : model.refresh,
                      child: Text(context.ui('Volver a verificar acceso')),
                    ),
                    TextButton(
                      onPressed: model.busy ? null : model.signOut,
                      child: Text(context.ui('Cerrar sesión')),
                    ),
                  ],
                  if (model?.busy == true)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: PawProgress()),
                    ),
                  if (model?.error != null)
                    Text(
                      context.ui(model!.error!),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (model?.message != null) Text(context.ui(model!.message!)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ClinicAccountScreen extends StatefulWidget {
  const ClinicAccountScreen({
    super.key,
    required this.model,
    this.identityBuilder,
    this.personalSpaceBuilder,
  });
  final Widget Function(BuildContext context)? identityBuilder;

  /// Abre «Mi espacio personal» (notas, horarios, ficha de emergencia).
  /// Es de la persona: no cambia la clinica activa.
  final Widget Function(BuildContext context)? personalSpaceBuilder;
  final AuthViewModel model;
  @override
  State<ClinicAccountScreen> createState() => _ClinicAccountScreenState();
}

class _ClinicAccountScreenState extends State<ClinicAccountScreen> {
  final _email = TextEditingController();
  final _clinicName = TextEditingController();
  final _inviteCode = TextEditingController();
  ClinicRole _role = ClinicRole.mvz;
  @override
  void dispose() {
    _email.dispose();
    _clinicName.dispose();
    _inviteCode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.model,
    builder: (context, _) {
      final model = widget.model;
      final theme = Theme.of(context);
      final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true;
      final dark = theme.brightness == Brightness.dark;
      ButtonStyle? actionStyle(Color accent, {bool logout = false}) {
        if (!neu) return null;
        final surface = theme.colorScheme.surface;
        return neuButtonStyle(
          dark,
          base: surface,
          ink: logout
              ? (dark ? const Color(0xffffafa9) : const Color(0xff9c3737))
              : theme.colorScheme.onSurface,
          gradient: [
            surface,
            Color.alphaBlend(accent.withValues(alpha: dark ? .14 : .09), surface),
          ],
        ).copyWith(
          side: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled)
                  ? null
                  : BorderSide(color: accent.withValues(alpha: .52))),
        );
      }

      return Scaffold(
        appBar: AppBar(
          title: const Text('Mi cuenta y clínicas'),
          actions: [
            IconButton(
              icon: const Icon(VetIcons.refresh),
              tooltip: 'Actualizar permisos',
              onPressed: model.busy ? null : model.refresh,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (model.active != null) ...[
                  VetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const VetIconBox(icon: VetIcons.hospital, accent: VetColors.brandAqua),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Espacio activo', style: theme.textTheme.labelMedium),
                            Text(model.active!.displayName, style: theme.textTheme.titleLarge),
                          ])),
                        ]),
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          VetStatusBadge(label: model.active!.role.label, kind: VetBadgeKind.information),
                          VetStatusBadge(label: model.offline ? 'Sin conexión' : 'Modo en línea', kind: model.offline ? VetBadgeKind.unverified : VetBadgeKind.success),
                          VetStatusBadge(label: '${model.memberships.length} áreas', kind: VetBadgeKind.information),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                if (widget.identityBuilder != null) ...[
                  widget.identityBuilder!(context),
                  const SizedBox(height: 16),
                ],
                if (model.repository is PersonalProfileRepository &&
                    model.repository.userId != null) ...[
                  AccentGlow(
                    color: theme.colorScheme.primary,
                    radius: 24,
                    emphasis: 0.45,
                    child: VetCard(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const VetIconBox(
                          icon: VetIcons.userCircle,
                          accent: VetColors.lilac,
                          size: 36,
                        ),
                        title: const Text(
                          'Mi perfil personal',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Nombre, cumpleaños, contacto, alergias y qué ve el equipo',
                        ),
                        trailing: const Icon(VetIcons.chevronRight),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => PersonalProfileScreen(
                              repository:
                                  model.repository as PersonalProfileRepository,
                              userId: model.repository.userId!,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (model.repository is TeamMessageRepository &&
                    model.repository is PersonalProfileRepository &&
                    model.active != null &&
                    !model.active!.isPersonal) ...[
                  VetCard(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const VetIconBox(icon: VetIcons.mail, accent: VetColors.brandSky, size: 36),
                      title: const Text(
                        'Mensajes del equipo',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Avisos a una persona o a todo el equipo',
                      ),
                      trailing: const Icon(VetIcons.chevronRight),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => MessagesLoader(
                            messages: model.repository as TeamMessageRepository,
                            profiles:
                                model.repository as PersonalProfileRepository,
                            clinicId: model.active!.clinicId,
                            userId: model.active!.userId,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (widget.personalSpaceBuilder != null) ...[
                  AccentGlow(
                    color: theme.colorScheme.primary,
                    radius: 24,
                    emphasis: 0.45,
                    child: VetCard(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const VetIconBox(
                          icon: VetIcons.userCircle,
                          accent: VetColors.lilac,
                          size: 36,
                        ),
                        title: const Text(
                          'Mi espacio personal',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Notas, recordatorios, horarios y ficha de emergencia',
                        ),
                        trailing: const Icon(VetIcons.chevronRight),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: widget.personalSpaceBuilder!,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (model.memberships.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(VetIcons.hospital, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Áreas de trabajo',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (model.personalAvailable &&
                      !model.memberships.any((m) => m.isPersonal)) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: model.busy
                            ? null
                            : model.createPersonalWorkspace,
                        icon: const Icon(VetIcons.user),
                        label: const Text('Crear mi área de trabajo personal'),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  for (final member in model.memberships) ...[
                    Semantics(
                      selected: model.active == member,
                      child: VetCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: InkWell(
                          onTap: model.busy
                              ? null
                              : () => model.selectClinic(member),
                          borderRadius: BorderRadius.circular(16),
                          child: Row(
                            children: [
                              AccentIcon(
                                member.isPersonal
                                    ? VetIcons.userCircle
                                    : VetIcons.hospital,
                                enabled: model.active == member,
                                color: model.active == member
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                                size: 26,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      member.displayName,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      member.isPersonal
                                          ? 'Pacientes y dosis propios, sin equipo'
                                          : member.role.label,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (model.active == member)
                                const VetStatusBadge(
                                  label: 'Activa',
                                  kind: VetBadgeKind.success,
                                )
                              else
                                const Icon(VetIcons.chevronRight, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 8),
                ],
                if (!model.offline &&
                    model.active != null &&
                    model.repository is PermissionRepository) ...[
                  OutlinedButton.icon(
                    style: actionStyle(VetColors.brandAqua),
                    onPressed: model.busy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => PermissionScreen(
                                model: model,
                                clinic: model.active!,
                              ),
                            ),
                          ),
                    icon: const Icon(VetIcons.shieldCheck),
                    label: const Text('Permisos y habilitación'),
                  ),
                  const SizedBox(height: 8),
                ],
                if (!model.offline &&
                    model.active != null &&
                    model.active?.isPersonal != true &&
                    model.repository is TeamDutyRepository) ...[
                  OutlinedButton.icon(
                    style: actionStyle(VetColors.brandSky),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            TeamDutyScreen(model: model, clinic: model.active!),
                      ),
                    ),
                    icon: const Icon(VetIcons.clock),
                    label: const Text('Equipo: horarios y faltas'),
                  ),
                  const SizedBox(height: 8),
                ],
                if (!model.offline &&
                    model.active?.role == ClinicRole.admin &&
                    model.active?.isPersonal != true) ...[
                  const SizedBox(height: 12),
                  if (model.repository is TeamRepository &&
                      (model.repository as TeamRepository)
                          .teamManagementAvailable) ...[
                    OutlinedButton.icon(
                      style: actionStyle(VetColors.lilac),
                      onPressed: model.busy
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => TeamScreen(
                                  model: model,
                                  clinic: model.active!,
                                ),
                              ),
                            ),
                      icon: const Icon(VetIcons.usersGroup),
                      label: const Text('Administrar equipo e invitaciones'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  VetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const VetIconBox(
                              icon: VetIcons.userPlus,
                              size: 36,
                              accent: VetColors.lilac,
                              softGlyphGlow: true,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Invitar a una persona a esta clínica',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Correo de la persona invitada',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(VetIcons.mail, size: 20),
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<ClinicRole>(
                          initialValue: _role,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Rol que le asignarás',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(VetIcons.idBadge, size: 20),
                          ),
                          items: ClinicRole.values
                              .map(
                                (role) => DropdownMenuItem(
                                  value: role,
                                  child: Text(role.label),
                                ),
                              )
                              .toList(),
                          onChanged: (role) {
                            if (role != null) setState(() => _role = role);
                          },
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: model.busy
                              ? null
                              : () {
                                  if (RegExp(
                                    r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                  ).hasMatch(_email.text.trim())) {
                                    model.invite(_email.text, _role);
                                  }
                                },
                          icon: const Icon(VetIcons.paperPlane, size: 18),
                          label: const Text('Generar código de invitación'),
                        ),
                        if (model.invitation != null) ...[
                          const SizedBox(height: 14),
                          const VetCallout(
                            text:
                                'Comparte este código con la persona invitada. Vence en 7 días y solo puede usarse una vez con su correo confirmado.',
                            kind: VetBadgeKind.information,
                            icon: VetIcons.shieldCheck,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: SelectableText(
                              model.invitation!,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!model.offline) ...[
                  VetCard(
                    child: ExpansionTile(
                      leading: const VetIconBox(icon: VetIcons.plusCircle, accent: VetColors.brandAqua, size: 36),
                      title: const Text(
                        'Agregar otra clínica',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      childrenPadding: const EdgeInsets.only(top: 8, bottom: 8),
                      children: [
                        TextField(
                          controller: _clinicName,
                          decoration: const InputDecoration(
                            labelText: 'Nombre de la nueva clínica',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: model.busy
                              ? null
                              : () {
                                  final name = _clinicName.text.trim();
                                  if (name.length >= 2 && name.length <= 120) {
                                    model.createClinic(name);
                                  }
                                },
                          child: const Text('Crear clínica'),
                        ),
                        const SizedBox(height: 16),
                        const Divider(height: 1),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _inviteCode,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Código de invitación',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: model.busy
                              ? null
                              : () {
                                  if (_inviteCode.text.trim().isNotEmpty) {
                                    model.joinClinic(_inviteCode.text);
                                  }
                                },
                          child: const Text('Unirme a una clínica'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: model.busy ? null : model.refresh,
                    icon: const Icon(VetIcons.refresh, size: 16),
                    label: const Text('Actualizar mis permisos'),
                  ),
                ),
                if (model.error != null) ...[
                  const SizedBox(height: 10),
                  VetCallout(
                    text: model.error!,
                    kind: VetBadgeKind.danger,
                    icon: VetIcons.alertTriangle,
                  ),
                ],
                if (model.busy) ...[
                  const SizedBox(height: 12),
                  const BrandProgressBar(),
                ],
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  style: actionStyle(const Color(0xffe57570), logout: true),
                  onPressed: model.busy
                      ? null
                      : () async {
                          await model.signOut();
                          if (context.mounted) Navigator.pop(context);
                        },
                  icon: const Icon(VetIcons.logout),
                  label: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
