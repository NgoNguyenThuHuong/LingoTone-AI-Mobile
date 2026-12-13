import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Password hashing and verification using PBKDF2-HMAC-SHA256 with per-user random salt.
class PasswordHasher {
  PasswordHasher({
    this.iterations = 100000,
    this.saltLength = 16,
    this.hashBits = 256,
  });

  final int iterations;
  final int saltLength;
  final int hashBits;

  static final Random _secureRandom = Random.secure();

  /// Hashes [password] into `pbkdf2_sha256$<iterations>$<salt_b64>$<hash_b64>`.
  Future<String> hash(String password) async {
    final salt = List<int>.generate(
      saltLength,
      (_) => _secureRandom.nextInt(256),
    );
    final derived = await _derive(password, salt, iterations, hashBits);
    return 'pbkdf2_sha256\$$iterations\$${base64UrlEncode(salt)}\$${base64UrlEncode(derived)}';
  }

  /// Verifies [password] against [encodedHash] using constant-time comparison.
  Future<bool> verify(String password, String encodedHash) async {
    final parts = encodedHash.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2_sha256') {
      return false;
    }
    final parsedIterations = int.tryParse(parts[1]);
    if (parsedIterations == null || parsedIterations <= 0) {
      return false;
    }

    late final List<int> salt;
    late final List<int> expected;
    try {
      salt = base64Url.decode(parts[2]);
      expected = base64Url.decode(parts[3]);
    } on FormatException {
      return false;
    }

    final actual = await _derive(
      password,
      salt,
      parsedIterations,
      expected.length * 8,
    );
    return _constantTimeEquals(actual, expected);
  }

  Future<List<int>> _derive(
    String password,
    List<int> salt,
    int iterCount,
    int bits,
  ) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterCount,
      bits: bits,
    );
    final secretKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    return secretKey.extractBytes();
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
