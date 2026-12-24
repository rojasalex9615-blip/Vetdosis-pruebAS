import 'dart:async';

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
  try {
    final fields = Uri.splitQueryString(uri.fragment);
    if (fields.length != 1 || !fields.containsKey('token_hash')) return null;
    final token = fields['token_hash']!;
    // Supabase TokenHash is opaque. Limit size and safe alphabet; the server
    // alone determines validity. This is not an authentication decision.
    return RegExp(r'^[A-Za-z0-9_-]{20,256}$').hasMatch(token) ? token : null;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

enum RegistrationConfirmationResult { confirmed, invalid, retry, unavailable }

typedef RegistrationVerifier = Future<RegistrationConfirmationResult> Function(
  String tokenHash,
);
