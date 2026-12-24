/// Only the dedicated HTTPS route may enter the signup confirmation flow.
/// Never accept generic success flags, arbitrary redirects, or session tokens.
const registrationQaHost = 'vetdosis-registro-qa.pages.dev';
const registrationConfirmationPath = '/app/confirmar-registro/';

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
