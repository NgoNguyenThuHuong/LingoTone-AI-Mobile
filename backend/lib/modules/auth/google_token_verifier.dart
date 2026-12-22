import 'dart:async';
import 'dart:convert';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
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

/// Verifies Google ID tokens locally using RS256 signatures and Google's JWKS.
class JwksGoogleTokenVerifier implements GoogleTokenVerifier {
  JwksGoogleTokenVerifier({
    required String expectedClientId,
    Set<String>? additionalClientIds,
    Set<String>? allowedAzpClientIds,
    Uri? jwksUri,
    http.Client? httpClient,
    DateTime Function()? clock,
    this.httpTimeout = const Duration(seconds: 10),
    this.clockSkew = const Duration(seconds: 60),
    this.defaultCacheTtl = const Duration(minutes: 5),
    this.minCacheTtl = const Duration(minutes: 1),
    this.maxCacheTtl = const Duration(hours: 24),
    this.minRefreshInterval = const Duration(seconds: 30),
  }) : _allowedClientIds = {
         if (expectedClientId.trim().isNotEmpty) expectedClientId.trim(),
         ...?additionalClientIds
             ?.map((e) => e.trim())
             .where((e) => e.isNotEmpty),
       },
       _allowedAzpClientIds = allowedAzpClientIds
           ?.map((e) => e.trim())
           .where((e) => e.isNotEmpty)
           .toSet(),
       _jwksUri = jwksUri ?? defaultGoogleJwksUri,
       _client = httpClient ?? http.Client(),
       _clock = clock ?? (() => DateTime.now().toUtc());

  static final Uri defaultGoogleJwksUri = Uri.https(
    'www.googleapis.com',
    '/oauth2/v3/certs',
  );

  static const Set<String> _validIssuers = {
    'accounts.google.com',
    'https://accounts.google.com',
  };

  final Set<String> _allowedClientIds;
  final Set<String>? _allowedAzpClientIds;
  final Uri _jwksUri;
  final http.Client _client;
  final DateTime Function() _clock;
  final Duration httpTimeout;
  final Duration clockSkew;
  final Duration defaultCacheTtl;
  final Duration minCacheTtl;
  final Duration maxCacheTtl;
  final Duration minRefreshInterval;

  Map<String, RSAPublicKey> _cachedKeys = const {};
  DateTime? _cacheExpiresAt;
  DateTime? _lastFetchAt;
  Future<Map<String, RSAPublicKey>>? _inFlightFetch;

  @override
  Future<GoogleIdentity> verifyIdToken(
    String idToken, {
    String? expectedNonce,
  }) async {
    if (_allowedClientIds.isEmpty) {
      throw ApiException.serviceUnavailable(
        'Google OAuth is not configured on the server.',
        code: 'GOOGLE_OAUTH_NOT_CONFIGURED',
      );
    }

    final parts = idToken.split('.');
    if (parts.length != 3 ||
        parts[0].isEmpty ||
        parts[1].isEmpty ||
        parts[2].isEmpty) {
      throw ApiException.unauthorizedCode(
        'Malformed Google ID token.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    final Map<String, dynamic> header;
    try {
      final decodedHeader = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[0]))),
      );
      if (decodedHeader is! Map<String, dynamic>) {
        throw const FormatException('Header is not a JSON object');
      }
      header = decodedHeader;
    } catch (_) {
      throw ApiException.unauthorizedCode(
        'Malformed Google ID token header.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    // Strict algorithm enforcement: only RS256 is accepted.
    final alg = header['alg']?.toString();
    if (alg != 'RS256') {
      throw ApiException.unauthorizedCode(
        'Unsupported Google ID token algorithm.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    final typ = header['typ']?.toString();
    if (typ != null && typ != 'JWT') {
      throw ApiException.unauthorizedCode(
        'Invalid Google ID token type.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    final kid = header['kid']?.toString().trim() ?? '';
    if (kid.isEmpty) {
      throw ApiException.unauthorizedCode(
        'Missing Google ID token key identifier.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    final key = await _resolvePublicKey(kid);
    if (key == null) {
      throw ApiException.unauthorizedCode(
        'Unknown Google ID token signing key.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    final JWT verifiedJwt;
    try {
      // Cryptographic RS256 signature verification happens before trusting payload.
      // Time-based claims (exp, nbf, iat) are validated below against injectable clock + skew.
      verifiedJwt = JWT.verify(
        idToken,
        key,
        checkHeaderType: false,
        checkExpiresIn: false,
        checkNotBefore: false,
      );
    } on JWTException {
      throw ApiException.unauthorizedCode(
        'Google ID token signature verification failed.',
        code: 'INVALID_GOOGLE_TOKEN',
      );
    }

    final payload = verifiedJwt.payload;
    if (payload is! Map<String, dynamic>) {
      throw ApiException.unauthorizedCode(
        'Malformed Google ID token claims.',
        code: 'INVALID_GOOGLE_CLAIMS',
      );
    }

    return _validateClaims(payload, expectedNonce: expectedNonce);
  }

  GoogleIdentity _validateClaims(
    Map<String, dynamic> claims, {
    String? expectedNonce,
  }) {
    final nowSeconds = _clock().toUtc().millisecondsSinceEpoch ~/ 1000;
    final skewSeconds = clockSkew.inSeconds;

    final iss = claims['iss']?.toString() ?? '';
    if (!_validIssuers.contains(iss)) {
      throw ApiException.unauthorizedCode(
        'Invalid Google ID token issuer.',
        code: 'INVALID_GOOGLE_CLAIMS',
      );
    }

    final rawAud = claims['aud'];
    bool audValid = false;
    var audIsList = false;
    if (rawAud is String) {
      audValid = _allowedClientIds.contains(rawAud);
    } else if (rawAud is List) {
      audIsList = true;
      final audList = rawAud.map((e) => e.toString()).toList();
      audValid = audList.any(_allowedClientIds.contains);
    }
    if (!audValid) {
      throw ApiException.unauthorizedCode(
        'Invalid Google ID token audience.',
        code: 'INVALID_GOOGLE_CLAIMS',
      );
    }

    final azp = claims['azp']?.toString().trim();
    if (audIsList) {
      if (azp == null || azp.isEmpty) {
        throw ApiException.unauthorizedCode(
          'Missing azp for multi-audience Google ID token.',
          code: 'INVALID_GOOGLE_CLAIMS',
        );
      }
      final azpAllowed =
          _allowedClientIds.contains(azp) ||
          (_allowedAzpClientIds?.contains(azp) ?? false);
      if (!azpAllowed) {
        throw ApiException.unauthorizedCode(
          'Invalid Google ID token authorized party.',
          code: 'INVALID_GOOGLE_CLAIMS',
        );
      }
    } else if (azp != null &&
        azp.isNotEmpty &&
        _allowedAzpClientIds != null &&
        _allowedAzpClientIds.isNotEmpty) {
      if (!_allowedClientIds.contains(azp) &&
          !_allowedAzpClientIds.contains(azp)) {
        throw ApiException.unauthorizedCode(
          'Invalid Google ID token authorized party.',
          code: 'INVALID_GOOGLE_CLAIMS',
        );
      }
    }

    final rawExp = claims['exp'];
    if (rawExp is! num) {
      throw ApiException.unauthorizedCode(
        'Missing or invalid Google ID token expiration.',
        code: 'INVALID_GOOGLE_CLAIMS',
      );
    }
    if (rawExp.toInt() <= nowSeconds - skewSeconds) {
      throw ApiException.unauthorizedCode(
        'Google ID token has expired.',
        code: 'INVALID_GOOGLE_CLAIMS',
      );
    }

    if (claims.containsKey('nbf')) {
      final rawNbf = claims['nbf'];
      if (rawNbf is! num || rawNbf.toInt() > nowSeconds + skewSeconds) {
        throw ApiException.unauthorizedCode(
          'Google ID token is not active yet.',
          code: 'INVALID_GOOGLE_CLAIMS',
        );
      }
    }

    if (claims.containsKey('iat')) {
      final rawIat = claims['iat'];
      if (rawIat is! num || rawIat.toInt() > nowSeconds + skewSeconds) {
        throw ApiException.unauthorizedCode(
          'Google ID token issued-at claim is invalid.',
          code: 'INVALID_GOOGLE_CLAIMS',
        );
      }
    }

    if (expectedNonce != null && expectedNonce.isNotEmpty) {
      final tokenNonce = claims['nonce']?.toString() ?? '';
      if (tokenNonce != expectedNonce) {
        throw ApiException.unauthorizedCode(
          'Google ID token nonce mismatch.',
          code: 'INVALID_GOOGLE_CLAIMS',
        );
      }
    }

    final sub = claims['sub']?.toString().trim() ?? '';
    final email = (claims['email']?.toString() ?? '').trim().toLowerCase();
    final emailVerifiedRaw = claims['email_verified'];
    final emailVerified =
        emailVerifiedRaw == true ||
        emailVerifiedRaw?.toString().toLowerCase() == 'true';

    if (sub.isEmpty || email.isEmpty || !emailVerified) {
      throw ApiException.unauthorizedCode(
        'Google ID token identity claims are incomplete or unverified.',
        code: 'INVALID_GOOGLE_CLAIMS',
      );
    }

    final name = (claims['name']?.toString() ?? '').trim();
    return GoogleIdentity(
      sub: sub,
      email: email,
      emailVerified: emailVerified,
      displayName: name.isNotEmpty ? name : email.split('@').first,
    );
  }

  Future<RSAPublicKey?> _resolvePublicKey(String kid) async {
    final now = _clock();
    final cacheValid =
        _cacheExpiresAt != null &&
        now.isBefore(_cacheExpiresAt!) &&
        _cachedKeys.isNotEmpty;

    if (cacheValid) {
      final hit = _cachedKeys[kid];
      if (hit != null) return hit;

      // Unknown kid: allow controlled refresh if outside anti-flooding window.
      final canRefreshForRotation =
          _lastFetchAt == null ||
          now.difference(_lastFetchAt!) >= minRefreshInterval;
      if (!canRefreshForRotation) {
        return null;
      }
    }

    final refreshed = await _refreshKeysSingleFlight();
    return refreshed[kid];
  }

  Future<Map<String, RSAPublicKey>> _refreshKeysSingleFlight() async {
    final existing = _inFlightFetch;
    if (existing != null) return existing;

    final future = _fetchAndCacheJwks();
    _inFlightFetch = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightFetch, future)) {
        _inFlightFetch = null;
      }
    }
  }

  Future<Map<String, RSAPublicKey>> _fetchAndCacheJwks() async {
    final now = _clock();
    _lastFetchAt = now;

    late final http.Response resp;
    try {
      resp = await _client.get(_jwksUri).timeout(httpTimeout);
    } catch (_) {
      throw ApiException.serviceUnavailable(
        'Unable to fetch Google JWKS at this time.',
        code: 'GOOGLE_VERIFICATION_UNAVAILABLE',
      );
    }

    if (resp.statusCode != 200) {
      throw ApiException.serviceUnavailable(
        'Google JWKS endpoint returned HTTP ${resp.statusCode}.',
        code: 'GOOGLE_VERIFICATION_UNAVAILABLE',
      );
    }

    final Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('JWKS body is not a JSON object');
      }
      body = decoded;
    } catch (_) {
      throw ApiException.serviceUnavailable(
        'Malformed Google JWKS response.',
        code: 'GOOGLE_VERIFICATION_UNAVAILABLE',
      );
    }

    final keysRaw = body['keys'];
    if (keysRaw is! List) {
      throw ApiException.serviceUnavailable(
        'Google JWKS response missing keys list.',
        code: 'GOOGLE_VERIFICATION_UNAVAILABLE',
      );
    }

    final parsedKeys = <String, RSAPublicKey>{};
    for (final item in keysRaw) {
      if (item is! Map<String, dynamic>) continue;
      final kty = item['kty']?.toString();
      final alg = item['alg']?.toString();
      final use = item['use']?.toString();
      final kid = item['kid']?.toString().trim() ?? '';
      if (kty != 'RSA' || kid.isEmpty) continue;
      if (alg != null && alg != 'RS256') continue;
      if (use != null && use != 'sig') continue;

      try {
        final jwtKey = JWTKey.fromJWK(item);
        if (jwtKey is RSAPublicKey) {
          parsedKeys[kid] = jwtKey;
        }
      } catch (_) {
        // Skip malformed individual JWK entries.
      }
    }

    if (parsedKeys.isEmpty) {
      throw ApiException.serviceUnavailable(
        'No valid RS256 public keys found in Google JWKS.',
        code: 'GOOGLE_VERIFICATION_UNAVAILABLE',
      );
    }

    final ttl = _parseCacheTtl(resp.headers);
    _cachedKeys = Map.unmodifiable(parsedKeys);
    _cacheExpiresAt = now.add(ttl);
    return _cachedKeys;
  }

  Duration _parseCacheTtl(Map<String, String> headers) {
    String? cacheControl;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'cache-control') {
        cacheControl = entry.value;
        break;
      }
    }
    if (cacheControl == null) return defaultCacheTtl;

    final match = RegExp(
      r'max-age\s*=\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(cacheControl);
    if (match == null) return defaultCacheTtl;

    final seconds = int.tryParse(match.group(1) ?? '');
    if (seconds == null || seconds <= 0) return minCacheTtl;

    final parsed = Duration(seconds: seconds);
    if (parsed < minCacheTtl) return minCacheTtl;
    if (parsed > maxCacheTtl) return maxCacheTtl;
    return parsed;
  }
}
