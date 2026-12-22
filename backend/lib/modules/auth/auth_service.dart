import '../../config/server_config.dart';
import '../../core/errors/api_exception.dart';
import '../../core/security/jwt_service.dart';
import '../../core/security/password_hasher.dart';
import 'auth_dtos.dart';
import 'auth_repository.dart';
import 'google_token_verifier.dart';

/// Authentication business logic for local email/password, JWT rotation, and Google OAuth.
class AuthService {
  AuthService({
    required AuthRepository repository,
    required PasswordHasher passwordHasher,
    required JwtService jwtService,
    required GoogleTokenVerifier googleVerifier,
    required ServerConfig config,
  }) : _repo = repository,
       _hasher = passwordHasher,
       _jwt = jwtService,
       _google = googleVerifier,
       _serverConfig = config;

  final AuthRepository _repo;
  final PasswordHasher _hasher;
  final JwtService _jwt;
  final GoogleTokenVerifier _google;
  final ServerConfig _serverConfig;

  Future<Map<String, dynamic>> register(Map<String, dynamic> body) async {
    final email = AuthValidators.normalizeEmail(body['email']);
    final password = AuthValidators.validatePassword(body['password']);
    final displayName = AuthValidators.validateDisplayName(body['displayName']);

    final passwordHash = await _hasher.hash(password);
    final user = await _repo.createLocalUser(
      email: email,
      displayName: displayName,
      passwordHash: passwordHash,
    );

    return _issueSessionTokens(user);
  }

  Future<Map<String, dynamic>> login(Map<String, dynamic> body) async {
    final email = AuthValidators.normalizeEmail(body['email']);
    final password = AuthValidators.validatePassword(body['password']);

    final record = await _repo.findByEmail(email);
    // Generic message prevents account enumeration.
    if (record == null || record.passwordHash == null) {
      throw ApiException.unauthorized('Invalid email or password.');
    }

    final valid = await _hasher.verify(password, record.passwordHash!);
    if (!valid) {
      throw ApiException.unauthorized('Invalid email or password.');
    }

    if (_hasher.needsRehash(record.passwordHash!)) {
      final upgradedHash = await _hasher.hash(password);
      await _repo.upgradePasswordHashIfUnchanged(
        userId: record.user.id,
        expectedOldHash: record.passwordHash!,
        newHash: upgradedHash,
      );
    }

    return _issueSessionTokens(record.user);
  }

  Future<Map<String, dynamic>> loginWithGoogle(
    Map<String, dynamic> body,
  ) async {
    final idToken = AuthValidators.requireNonEmptyString(
      body['idToken'],
      'idToken',
    );
    final identity = await _google.verifyIdToken(idToken);

    final existingBySub = await _repo.findByGoogleSub(identity.sub);
    if (existingBySub != null) {
      return _issueSessionTokens(existingBySub.user);
    }

    // Refuse silent account linking when a local password account owns this email.
    final existingByEmail = await _repo.findByEmail(identity.email);
    if (existingByEmail != null) {
      throw ApiException.conflict(
        'An account with this email already exists with another sign-in method.',
        code: 'EMAIL_COLLISION',
      );
    }

    final user = await _repo.createGoogleUser(
      email: identity.email,
      displayName: identity.displayName,
      googleSub: identity.sub,
    );
    return _issueSessionTokens(user);
  }

  Future<Map<String, dynamic>> refresh(Map<String, dynamic> body) async {
    final rawRefresh = AuthValidators.requireNonEmptyString(
      body['refreshToken'],
      'refreshToken',
    );
    final oldHash = await _jwt.hashRefreshToken(rawRefresh);
    final newRaw = _jwt.generateRefreshToken();
    final newHash = await _jwt.hashRefreshToken(newRaw);
    final newExpiresAt = DateTime.now().toUtc().add(
      _serverConfig.refreshTokenTtl,
    );

    final user = await _repo.rotateRefreshToken(
      oldTokenHash: oldHash,
      newTokenHash: newHash,
      newExpiresAt: newExpiresAt,
    );

    final accessToken = _jwt.issueAccessToken(
      userId: user.id,
      email: user.email,
    );
    return {
      'accessToken': accessToken,
      'refreshToken': newRaw,
      'expiresInSeconds': _serverConfig.accessTokenTtl.inSeconds,
      'user': user.toJson(),
    };
  }

  Future<void> logout(Map<String, dynamic> body) async {
    final rawRefresh = AuthValidators.requireNonEmptyString(
      body['refreshToken'],
      'refreshToken',
    );
    final hash = await _jwt.hashRefreshToken(rawRefresh);
    await _repo.revokeRefreshToken(hash);
  }

  Future<void> forgotPassword() async {
    throw ApiException.notImplemented(
      'Password reset & email delivery is deferred to a dedicated issue.',
      code: 'PASSWORD_RESET_NOT_IMPLEMENTED',
    );
  }

  Future<Map<String, dynamic>> _issueSessionTokens(UserDto user) async {
    final accessToken = _jwt.issueAccessToken(
      userId: user.id,
      email: user.email,
    );
    final rawRefresh = _jwt.generateRefreshToken();
    final refreshHash = await _jwt.hashRefreshToken(rawRefresh);
    final expiresAt = DateTime.now().toUtc().add(_serverConfig.refreshTokenTtl);

    await _repo.saveRefreshToken(
      userId: user.id,
      tokenHash: refreshHash,
      expiresAt: expiresAt,
    );

    return {
      'accessToken': accessToken,
      'refreshToken': rawRefresh,
      'expiresInSeconds': _serverConfig.accessTokenTtl.inSeconds,
      'user': user.toJson(),
    };
  }
}
