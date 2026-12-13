import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/errors/api_exception.dart';

/// Verified Google user identity extracted from a server-verified ID token.
class GoogleIdentity {
  const GoogleIdentity({
    required this.sub,
    required this.email,
    required this.emailVerified,
    required this.displayName,
  });

  final String sub;
  final String email;
  final bool emailVerified;
  final String displayName;
}

/// Contract for verifying Google ID tokens on the server.
abstract class GoogleTokenVerifier {
  Future<GoogleIdentity> verifyIdToken(String idToken);
}

/// Verifies Google ID tokens via Google's `tokeninfo` endpoint using [http.Client].
class HttpGoogleTokenVerifier implements GoogleTokenVerifier {
  HttpGoogleTokenVerifier({
    required this.expectedClientId,
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  final String expectedClientId;
  final http.Client _client;

  static const Set<String> _validIssuers = {
    'accounts.google.com',
    'https://accounts.google.com',
  };

  @override
  Future<GoogleIdentity> verifyIdToken(String idToken) async {
    if (expectedClientId.isEmpty) {
      throw ApiException.serviceUnavailable(
        'Google OAuth is not configured on the server.',
        code: 'GOOGLE_OAUTH_NOT_CONFIGURED',
      );
    }

    final uri = Uri.https('oauth2.googleapis.com', '/tokeninfo', {
      'id_token': idToken,
    });

    late final http.Response resp;
    try {
      resp = await _client.get(uri).timeout(const Duration(seconds: 10));
    } catch (_) {
      throw ApiException.serviceUnavailable(
        'Unable to verify Google ID token at this time.',
        code: 'GOOGLE_VERIFICATION_UNAVAILABLE',
      );
    }

    if (resp.statusCode != 200) {
      throw ApiException.unauthorizedCode(
        'Invalid Google ID token.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    final decoded = jsonDecode(resp.body);
    if (decoded is! Map<String, dynamic>) {
      throw ApiException.unauthorized('Malformed Google token response.');
    }

    final aud = decoded['aud']?.toString() ?? '';
    final iss = decoded['iss']?.toString() ?? '';
    final sub = decoded['sub']?.toString() ?? '';
    final email = (decoded['email']?.toString() ?? '').trim().toLowerCase();
    final emailVerifiedRaw = decoded['email_verified']
        ?.toString()
        .toLowerCase();
    final emailVerified = emailVerifiedRaw == 'true';
    final expSeconds = int.tryParse(decoded['exp']?.toString() ?? '') ?? 0;
    final nowSeconds = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;

    if (aud != expectedClientId ||
        !_validIssuers.contains(iss) ||
        sub.isEmpty ||
        email.isEmpty ||
        !emailVerified ||
        expSeconds <= nowSeconds) {
      throw ApiException.unauthorizedCode(
        'Google ID token claims verification failed.',
        code: 'INVALID_GOOGLE_CLAIMS',
      );
    }

    final name = (decoded['name']?.toString() ?? '').trim();
    return GoogleIdentity(
      sub: sub,
      email: email,
      emailVerified: emailVerified,
      displayName: name.isNotEmpty ? name : email.split('@').first,
    );
  }
}
