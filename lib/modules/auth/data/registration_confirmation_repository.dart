import 'dart:convert';
import 'package:http/http.dart' as http;
import '../domain/registration_confirmation.dart';

/// Isolated confirmation; no change to the primary Supabase client or
/// existing device session. Never persist, forward, or log returned tokens.
class RegistrationConfirmationRepository {
  RegistrationConfirmationRepository(this.project, this.publishableKey, this.client);

  final Uri project;
  final String publishableKey;
  final http.Client client;

  Future<RegistrationConfirmationResult> verify(String tokenHash) async {
    if (project.scheme != 'https' ||
        project.host != 'wtrelwtztkddfktrfdpb.supabase.co' ||
        project.hasPort ||
        project.userInfo.isNotEmpty ||
        project.hasQuery || project.hasFragment ||
        (project.path.isNotEmpty && project.path != '/') ||
        publishableKey.isEmpty) {
      return RegistrationConfirmationResult.unavailable;
    }

    try {
      final response = await client.post(
        project.replace(path: '/auth/v1/verify', query: null, fragment: null),
        headers: {
          'apikey': publishableKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'token_hash': tokenHash, 'type': 'signup'}),
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode == 429 || response.statusCode >= 500) {
        return RegistrationConfirmationResult.retry;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return RegistrationConfirmationResult.invalid;
      }

      final payload = jsonDecode(response.body);
      if (payload is! Map<String, dynamic>) {
        return RegistrationConfirmationResult.retry;
      }
      final user = payload['user'];
      final confirmedAt = user is Map<String, dynamic>
          ? user['email_confirmed_at']
          : null;
      // Discard/revoke just the fresh verification session; never log out
      // a pre-existing app session or enable access without a password.
      final accessToken = payload['access_token'];
      if (accessToken is String && accessToken.isNotEmpty) {
        try {
          await client.post(
            project.replace(
              path: '/auth/v1/logout',
              queryParameters: {'scope': 'local'},
              fragment: null,
            ),
            headers: {
              'apikey': publishableKey,
              'Authorization': 'Bearer $accessToken',
            },
          ).timeout(const Duration(seconds: 8));
        } catch (_) {
          // The token was never written to storage or used for app access.
        }
      }

      return confirmedAt is String &&
              DateTime.tryParse(confirmedAt) != null &&
              accessToken is String &&
              accessToken.isNotEmpty
          ? RegistrationConfirmationResult.confirmed
          : RegistrationConfirmationResult.retry;
    } catch (_) {
      return RegistrationConfirmationResult.retry;
    }
  }
}
