import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart' hide SecretKey;
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';

import '../../config/server_config.dart';
import '../errors/api_exception.dart';

/// Verified claims extracted from an access JWT.
class AccessTokenClaims {
  const AccessTokenClaims({
    required this.userId,
    required this.email,
    required this.tokenType,
  });

  final String userId;
  final String email;
  final String tokenType;
}

/// Signs and verifies HS256 JWT access tokens and generates opaque refresh tokens.
class JwtService {
  JwtService(this._config);

  final ServerConfig _config;
  static final Random _secureRandom = Random.secure();

  /// Issues a short-lived HS256 access token (`token_type = "access"`).
  String issueAccessToken({required String userId, required String email}) {
    final jwt = JWT(
      {'sub': userId, 'email': email, 'token_type': 'access'},
      issuer: _config.jwtIssuer,
      audience: Audience.one(_config.jwtAudience),
      subject: userId,
    );

    return jwt.sign(
      SecretKey(_config.jwtSecret),
      algorithm: JWTAlgorithm.HS256,
      expiresIn: _config.accessTokenTtl,
    );
  }

  /// Verifies [token] strictly allowing HS256, valid signature, issuer, audience, exp, and `access` type.
  AccessTokenClaims verifyAccessToken(String token) {
    _assertAllowedAlgorithm(token);

    try {
      final verified = JWT.verify(
        token,
        SecretKey(_config.jwtSecret),
        issuer: _config.jwtIssuer,
        audience: Audience.one(_config.jwtAudience),
        checkExpiresIn: true,
      );

      final payload = verified.payload;
      if (payload is! Map<String, dynamic>) {
        throw ApiException.unauthorized('Invalid token payload.');
      }

      final tokenType = payload['token_type']?.toString();
      final userId = payload['sub']?.toString();
      final email = payload['email']?.toString() ?? '';

      if (tokenType != 'access' || userId == null || userId.isEmpty) {
        throw ApiException.unauthorized('Invalid access token claims.');
      }

      return AccessTokenClaims(
        userId: userId,
        email: email,
        tokenType: tokenType!,
      );
    } on JWTExpiredException {
      throw ApiException.unauthorized('Access token has expired.');
    } on JWTException {
      throw ApiException.unauthorized('Invalid access token.');
    }
  }

  /// Generates a 256-bit cryptographically random opaque refresh token.
  String generateRefreshToken() {
    final bytes = List<int>.generate(32, (_) => _secureRandom.nextInt(256));
    return base64UrlEncode(bytes);
  }

  /// Computes SHA-256 hex digest of [rawToken] so plaintext refresh tokens are never stored.
  Future<String> hashRefreshToken(String rawToken) async {
    final digest = await Sha256().hash(utf8.encode(rawToken));
    return digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  void _assertAllowedAlgorithm(String token) {
    final parts = token.split('.');
    if (parts.length != 3) {
      throw ApiException.unauthorized('Malformed JWT.');
    }
    try {
      final headerJson = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[0])),
      );
      final header = jsonDecode(headerJson);
      if (header is! Map<String, dynamic> || header['alg'] != 'HS256') {
        throw ApiException.unauthorized('Unsupported JWT algorithm.');
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException.unauthorized('Malformed JWT header.');
    }
  }
}
