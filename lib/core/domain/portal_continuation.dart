import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

enum PortalContinuation { registration, interest }

/// Only the integrated HTTPS portal mounts Flutter at /app/.
/// Never copy a query, token, email, fragment, or arbitrary redirect target.
Uri? portalContinuationUri(Uri current, PortalContinuation state, {String? language}) {
  if (current.scheme != 'https' ||
      current.host.isEmpty ||
      current.userInfo.isNotEmpty ||
      (current.path != '/app/' && current.path != '/app')) {
    return null;
  }
  final hints = current.queryParametersAll['lang'];
  final english = language == 'en' ||
      (language == null && hints != null && hints.length == 1 && hints.single == 'en');
  final path = switch (state) {
    PortalContinuation.registration =>
      english ? '/en/welcome/registration/' : '/bienvenida/registro/',
    PortalContinuation.interest =>
      english ? '/en/welcome/interest/' : '/bienvenida/solicitud/',
  };
  return Uri(
    scheme: current.scheme,
    host: current.host,
    port: current.hasPort ? current.port : null,
    path: path,
  );
}

/// Native deployments keep the existing in-app confirmation.
Future<void> openPortalContinuation(PortalContinuation state, {String? language}) async {
  if (!kIsWeb) return;
  final uri = portalContinuationUri(Uri.base, state, language: language);
  if (uri == null) return;
  try {
    await launchUrl(uri, webOnlyWindowName: '_self');
  } catch (_) {
    // The existing in-app confirmation remains visible if navigation fails.
  }
}
