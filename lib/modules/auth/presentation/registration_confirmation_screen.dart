import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/localization/ui_copy.dart';
import '../../../core/widgets/neu_identity.dart';
import '../domain/registration_confirmation.dart';
import 'auth_screen.dart';
import 'auth_view_model.dart';

/// Retains the existing application and its sessions underneath a dedicated
/// confirmation route. Only the exact QA HTTPS link can open it.
class RegistrationConfirmationCoordinator extends StatefulWidget {
  const RegistrationConfirmationCoordinator({
    super.key,
    required this.navigatorKey,
    required this.auth,
    required this.verify,
    required this.initialLink,
    required this.onLanguageChanged,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final AuthViewModel? auth;
  final RegistrationVerifier verify;
  final RegistrationInitialLink? initialLink;
  final ValueChanged<String> onLanguageChanged;
  final Widget child;

  @override
  State<RegistrationConfirmationCoordinator> createState() =>
      _RegistrationConfirmationCoordinatorState();
}

class _RegistrationConfirmationCoordinatorState
    extends State<RegistrationConfirmationCoordinator> {
  StreamSubscription<Uri>? _links;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialLink?.take();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_present(initial));
      });
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _links = AppLinks().uriLinkStream.listen(
        (uri) => unawaited(_present(uri)),
        onError: (Object _) {},
      );
    }
  }

  @override
  void dispose() {
    unawaited(_links?.cancel());
    super.dispose();
  }

  Future<void> _present(Uri uri) async {
    if (!mounted || _showing || !isRegistrationConfirmationUri(uri)) return;
    final nav = widget.navigatorKey.currentState;
    if (nav == null || !nav.mounted) return;
    _showing = true;
    try {
      final goToLogin = await nav.push<bool>(
        MaterialPageRoute(
          builder: (_) => RegistrationConfirmationScreen(
            tokenHash: registrationTokenHash(uri),
            verify: widget.verify,
            existingSession: widget.auth?.signedIn == true,
            autoConfirm: !kIsWeb,
          ),
        ),
      );
      if (goToLogin != true ||
          !mounted ||
          !nav.mounted ||
          widget.auth?.signedIn == true ||
          widget.auth?.recoveringPassword == true) {
        return;
      }
      // Do not replace an existing user's session or recovery flow.
      await nav.push<void>(
        MaterialPageRoute(
          builder: (_) => AuthScreen(
            model: widget.auth,
            configured: widget.auth != null,
            onLanguageChanged: widget.onLanguageChanged,
          ),
        ),
      );
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class RegistrationConfirmationScreen extends StatefulWidget {
  const RegistrationConfirmationScreen({
    super.key,
    required this.tokenHash,
    required this.verify,
    this.existingSession = false,
    this.autoConfirm = false,
  });

  final String? tokenHash;
  final RegistrationVerifier verify;
  final bool existingSession;
  final bool autoConfirm;

  @override
  State<RegistrationConfirmationScreen> createState() =>
      _RegistrationConfirmationScreenState();
}

class _RegistrationConfirmationScreenState
    extends State<RegistrationConfirmationScreen> {
  bool _busy = false;
  RegistrationConfirmationResult? _result;
  String? _tokenHash;

  @override
  void initState() {
    super.initState();
    _tokenHash = widget.tokenHash;
    if (_tokenHash == null) _result = RegistrationConfirmationResult.invalid;
    // A verified Android app link is a direct user action; a browser asks
    // for a click so email preview scanners cannot consume the token.
    if (_tokenHash != null && widget.autoConfirm) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_confirm());
      });
    }
  }

  Future<void> _confirm() async {
    final token = _tokenHash;
    if (token == null || _busy) return;
    setState(() => _busy = true);
    RegistrationConfirmationResult result;
    try {
      result = await widget.verify(token);
    } catch (_) {
      result = RegistrationConfirmationResult.retry;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
      if (result != RegistrationConfirmationResult.retry) _tokenHash = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final english = context.uiEnglish;
    final theme = Theme.of(context);
    final confirmed = _result == RegistrationConfirmationResult.confirmed;
    final retry = _result == RegistrationConfirmationResult.retry;
    final terminal = _result == RegistrationConfirmationResult.invalid ||
        _result == RegistrationConfirmationResult.unavailable;
    final title = confirmed
        ? (english ? 'Registration successful!' : '¡Registro exitoso!')
        : terminal
        ? (english ? 'Could not confirm email' : 'No se pudo confirmar el correo')
        : (english ? 'Confirm your email' : 'Confirma tu correo');
    final description = confirmed
        ? (english
            ? 'Your email is confirmed. You can sign in with your password.'
            : 'Tu correo está confirmado. Ya puedes iniciar sesión con tu contraseña.')
        : terminal
        ? (english
            ? 'The link could be expired, already used, or unavailable. Sign in if your account is confirmed, or request another email.'
            : 'El enlace pudo caducar, haberse usado o no estar disponible. Si tu cuenta ya está confirmada, inicia sesión; si no, solicita otro correo.')
        : retry
        ? (english
            ? 'We could not verify the result. Try again or sign in if your email has already been confirmed.'
            : 'No pudimos verificar el resultado. Inténtalo otra vez o inicia sesión si tu correo ya está confirmado.')
        : (english
            ? 'Verify your email to finish creating your VetDosis account.'
            : 'Verifica tu correo para terminar de crear tu cuenta de VetDosis.');
    return Scaffold(
      appBar: AppBar(title: const Text('VetDosis Pro')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const VetDosisBrand(large: true),
                      const SizedBox(height: 24),
                      Icon(
                        confirmed ? Icons.check_circle_outline : Icons.mark_email_unread_outlined,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(title, textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 12),
                      Text(description, textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      if (_busy) const Center(child: CircularProgressIndicator()),
                      if (!_busy && !confirmed && !terminal)
                        FilledButton(
                          onPressed: _confirm,
                          child: Text(retry
                              ? (english ? 'Try again' : 'Reintentar')
                              : (english ? 'Confirm email' : 'Confirmar correo')),
                        ),
                      if (!_busy && (confirmed || terminal || retry))
                        FilledButton.tonal(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: Text(widget.existingSession
                              ? (english ? 'Return to VetDosis' : 'Volver a VetDosis')
                              : (english ? 'Sign in' : 'Iniciar sesión')),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
