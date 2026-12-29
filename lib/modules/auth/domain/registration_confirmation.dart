/// Only the dedicated HTTPS route may enter the signup confirmation flow.
/// Never accept generic success flags, arbitrary redirects, or session tokens.
const registrationQaHost = 'vetdosis-registro-qa.pages.dev';
const registrationConfirmationPath = '/app/confirmar-registro/';

/// The signup email for the isolated QA site uses this exact destination.
/// Recovery and OAuth must continue to use their existing redirect.
/// Do not send the user through a production fallback or carry query data.
String? qaRegistrationRedirect(Uri current, String channel) {
  if (channel != 'beta' ||
      current.scheme != 'https' ||
      current.host != registrationQaHost ||
      current.hasPort ||
      current.userInfo.isNotEmpty ||
      (current.path != '/app/' && current.path != '/app')) {
    return null;
  }
  return 'https://$registrationQaHost$registrationConfirmationPath';
}

bool isRegistrationConfirmationUri(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host == registrationQaHost &&
    !uri.hasPort &&
    uri.userInfo.isEmpty &&
    uri.path == registrationConfirmationPath;

String? registrationTokenHash(Uri uri) {
  if (!isRegistrationConfirmationUri(uri) || uri.hasQuery) return null;
  // A single literal token field only; duplicate keys and encoded
  // separators cannot be normalized into an apparently valid link.
  final match = RegExp(r'^token_hash=([A-Za-z0-9_-]{20,256})$')
      .firstMatch(uri.fragment);
  return match?.group(1);
}

enum RegistrationConfirmationResult { confirmed, invalid, retry, unavailable }

typedef RegistrationVerifier = Future<RegistrationConfirmationResult> Function(
  String tokenHash,
);

/// Single-use inbox for the cold-start link; do not keep the secret after
/// a new navigator or theme rebuilds.
class RegistrationInitialLink {
  RegistrationInitialLink(this._uri);
  Uri? _uri;

  Uri? take() {
    final uri = _uri;
    _uri = null;
    return uri;
  }
}
