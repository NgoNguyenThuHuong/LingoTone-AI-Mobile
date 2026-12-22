import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../errors/api_exception.dart';

/// Password hashing and verification using Argon2id (OWASP primary profile)
/// with bounded isolate concurrency and legacy PBKDF2-HMAC-SHA256 verification.
class PasswordHasher {
  PasswordHasher({
    this.memoryKiB = defaultMemoryKiB,
    this.iterations = defaultIterations,
    this.parallelism = defaultParallelism,
    this.saltLength = defaultSaltLength,
    this.hashLength = defaultHashLength,
    this.maxConcurrentJobs = defaultMaxConcurrentJobs,
    this.maxQueueSize = defaultMaxQueueSize,
    this.jobTimeout = const Duration(seconds: 15),
    this.pbkdf2LegacyIterations = 100000,
  }) {
    if (memoryKiB < minAllowedMemoryKiB || memoryKiB > maxAllowedMemoryKiB) {
      throw RangeError.range(
        memoryKiB,
        minAllowedMemoryKiB,
        maxAllowedMemoryKiB,
        'memoryKiB',
      );
    }
    if (iterations < minAllowedIterations ||
        iterations > maxAllowedIterations) {
      throw RangeError.range(
        iterations,
        minAllowedIterations,
        maxAllowedIterations,
        'iterations',
      );
    }
    if (parallelism < minAllowedParallelism ||
        parallelism > maxAllowedParallelism) {
      throw RangeError.range(
        parallelism,
        minAllowedParallelism,
        maxAllowedParallelism,
        'parallelism',
      );
    }
    if (saltLength < minSaltBytes || saltLength > maxSaltBytes) {
      throw RangeError.range(
        saltLength,
        minSaltBytes,
        maxSaltBytes,
        'saltLength',
      );
    }
    if (hashLength < minHashBytes || hashLength > maxHashBytes) {
      throw RangeError.range(
        hashLength,
        minHashBytes,
        maxHashBytes,
        'hashLength',
      );
    }
    if (maxConcurrentJobs <= 0) {
      throw ArgumentError.value(maxConcurrentJobs, 'maxConcurrentJobs');
    }
    if (maxQueueSize < 0) {
      throw ArgumentError.value(maxQueueSize, 'maxQueueSize');
    }
  }

  /// OWASP Password Storage Cheat Sheet primary Argon2id recommendation:
  /// 19 MiB (19456 KiB), 2 iterations, parallelism 1.
  static const int defaultMemoryKiB = 19456;
  static const int defaultIterations = 2;
  static const int defaultParallelism = 1;
  static const int defaultSaltLength = 16; // 128 bits
  static const int defaultHashLength = 32; // 256 bits
  static const int argon2Version = 19;

  static const int defaultMaxConcurrentJobs = 4;
  static const int defaultMaxQueueSize = 16;

  // Safe parameter bounds when parsing stored hashes to prevent DoS.
  static const int minAllowedMemoryKiB = 1024;
  static const int maxAllowedMemoryKiB = 65536;
  static const int minAllowedIterations = 1;
  static const int maxAllowedIterations = 10;
  static const int minAllowedParallelism = 1;
  static const int maxAllowedParallelism = 4;
  static const int minSaltBytes = 16;
  static const int maxSaltBytes = 64;
  static const int minHashBytes = 16;
  static const int maxHashBytes = 64;
  static const int minPbkdf2Iterations = 1000;
  static const int maxPbkdf2Iterations = 1000000;

  final int memoryKiB;
  final int iterations;
  final int parallelism;
  final int saltLength;
  final int hashLength;
  final int maxConcurrentJobs;
  final int maxQueueSize;
  final Duration jobTimeout;
  final int pbkdf2LegacyIterations;

  static final Random _secureRandom = Random.secure();

  int _activeJobs = 0;
  final Queue<Completer<void>> _waitQueue = Queue<Completer<void>>();

  int get activeJobs => _activeJobs;
  int get queuedJobs => _waitQueue.length;

  /// Hashes [password] into PHC Argon2id format:
  /// `$argon2id$v=19$m=<mem>,t=<iter>,p=<par>$<salt_b64>$<hash_b64>`.
  Future<String> hash(String password) async {
    final salt = List<int>.generate(
      saltLength,
      (_) => _secureRandom.nextInt(256),
    );
    final mem = memoryKiB;
    final iter = iterations;
    final par = parallelism;
    final len = hashLength;

    final derived = await _runBounded(
      () => _deriveArgon2id(
        password: password,
        salt: salt,
        memoryKiB: mem,
        iterations: iter,
        parallelism: par,
        hashLength: len,
      ),
    );

    final saltB64 = _encodeNoPad(salt);
    final hashB64 = _encodeNoPad(derived);
    return '\$argon2id\$v=$argon2Version\$m=$mem,t=$iter,p=$par\$$saltB64\$$hashB64';
  }

  /// Verifies [password] against [encodedHash] (Argon2id or legacy PBKDF2-SHA256)
  /// using constant-time comparison in a bounded worker isolate.
  Future<bool> verify(String password, String encodedHash) async {
    if (encodedHash.startsWith(r'$argon2id$')) {
      final parsed = _parseArgon2id(encodedHash);
      if (parsed == null) return false;

      final actual = await _runBounded(
        () => _deriveArgon2id(
          password: password,
          salt: parsed.salt,
          memoryKiB: parsed.memoryKiB,
          iterations: parsed.iterations,
          parallelism: parsed.parallelism,
          hashLength: parsed.hash.length,
        ),
      );
      return _constantTimeEquals(actual, parsed.hash);
    }

    if (encodedHash.startsWith('pbkdf2_sha256\$')) {
      final parsed = _parseLegacyPbkdf2(encodedHash);
      if (parsed == null) return false;

      final actual = await _runBounded(
        () => _derivePbkdf2(
          password: password,
          salt: parsed.salt,
          iterations: parsed.iterations,
          bits: parsed.hash.length * 8,
        ),
      );
      return _constantTimeEquals(actual, parsed.hash);
    }

    return false;
  }

  /// Returns true if [encodedHash] is a valid legacy or weaker hash that should
  /// be upgraded to the current Argon2id parameters on successful login.
  bool needsRehash(String encodedHash) {
    if (encodedHash.startsWith('pbkdf2_sha256\$')) {
      return _parseLegacyPbkdf2(encodedHash) != null;
    }
    if (encodedHash.startsWith(r'$argon2id$')) {
      final parsed = _parseArgon2id(encodedHash);
      if (parsed == null) return false;
      return parsed.version != argon2Version ||
          parsed.memoryKiB < memoryKiB ||
          parsed.iterations < iterations ||
          parsed.parallelism < parallelism ||
          parsed.hash.length < hashLength;
    }
    return false;
  }

  Future<T> _runBounded<T>(Future<T> Function() computation) async {
    if (_activeJobs >= maxConcurrentJobs) {
      if (_waitQueue.length >= maxQueueSize) {
        throw ApiException.serviceUnavailable(
          'Authentication service is busy. Please try again shortly.',
          code: 'HASH_QUEUE_OVERLOAD',
        );
      }
      final gate = Completer<void>();
      _waitQueue.add(gate);
      await gate.future;
    }

    _activeJobs++;
    final isolateFuture = Isolate.run(computation);
    unawaited(
      isolateFuture.then<void>((_) {}, onError: (_) {}).whenComplete(() {
        _activeJobs--;
        if (_waitQueue.isNotEmpty) {
          _waitQueue.removeFirst().complete();
        }
      }),
    );
    try {
      return await isolateFuture.timeout(jobTimeout);
    } on TimeoutException {
      throw ApiException.serviceUnavailable(
        'Password verification timed out.',
        code: 'HASH_TIMEOUT',
      );
    }
  }

  static Future<List<int>> _deriveArgon2id({
    required String password,
    required List<int> salt,
    required int memoryKiB,
    required int iterations,
    required int parallelism,
    required int hashLength,
  }) async {
    final algorithm = Argon2id(
      memory: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: hashLength,
    );
    final secretKey = await algorithm.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    return secretKey.extractBytes();
  }

  static Future<List<int>> _derivePbkdf2({
    required String password,
    required List<int> salt,
    required int iterations,
    required int bits,
  }) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: bits,
    );
    final secretKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    return secretKey.extractBytes();
  }

  static String _encodeNoPad(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static List<int>? _decodeB64Flexible(String raw) {
    if (raw.isEmpty) return null;
    try {
      return base64Url.decode(base64Url.normalize(raw));
    } on FormatException {
      try {
        return base64.decode(base64.normalize(raw));
      } on FormatException {
        return null;
      }
    }
  }

  static _ParsedArgon2id? _parseArgon2id(String encodedHash) {
    // Format: $argon2id$v=19$m=19456,t=2,p=1$<salt>$<hash>
    final parts = encodedHash.split(r'$');
    if (parts.length != 6 || parts[0].isNotEmpty || parts[1] != 'argon2id') {
      return null;
    }
    if (!parts[2].startsWith('v=')) return null;
    final version = int.tryParse(parts[2].substring(2));
    if (version != argon2Version) return null;

    final params = <String, int>{};
    for (final kv in parts[3].split(',')) {
      final idx = kv.indexOf('=');
      if (idx <= 0) return null;
      final k = kv.substring(0, idx);
      final v = int.tryParse(kv.substring(idx + 1));
      if (v == null) return null;
      params[k] = v;
    }
    if (params.length != 3 ||
        !params.containsKey('m') ||
        !params.containsKey('t') ||
        !params.containsKey('p')) {
      return null;
    }

    final mem = params['m']!;
    final iter = params['t']!;
    final par = params['p']!;
    if (mem < minAllowedMemoryKiB ||
        mem > maxAllowedMemoryKiB ||
        iter < minAllowedIterations ||
        iter > maxAllowedIterations ||
        par < minAllowedParallelism ||
        par > maxAllowedParallelism) {
      return null;
    }

    final salt = _decodeB64Flexible(parts[4]);
    final hash = _decodeB64Flexible(parts[5]);
    if (salt == null ||
        hash == null ||
        salt.length < minSaltBytes ||
        salt.length > maxSaltBytes ||
        hash.length < minHashBytes ||
        hash.length > maxHashBytes) {
      return null;
    }

    return _ParsedArgon2id(
      version: version!,
      memoryKiB: mem,
      iterations: iter,
      parallelism: par,
      salt: salt,
      hash: hash,
    );
  }

  static _ParsedPbkdf2? _parseLegacyPbkdf2(String encodedHash) {
    final parts = encodedHash.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2_sha256') {
      return null;
    }
    final parsedIterations = int.tryParse(parts[1]);
    if (parsedIterations == null ||
        parsedIterations < minPbkdf2Iterations ||
        parsedIterations > maxPbkdf2Iterations) {
      return null;
    }
    final salt = _decodeB64Flexible(parts[2]);
    final expected = _decodeB64Flexible(parts[3]);
    if (salt == null ||
        expected == null ||
        salt.length < minSaltBytes ||
        salt.length > maxSaltBytes ||
        expected.length < minHashBytes ||
        expected.length > maxHashBytes) {
      return null;
    }
    return _ParsedPbkdf2(
      iterations: parsedIterations,
      salt: salt,
      hash: expected,
    );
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

class _ParsedArgon2id {
  const _ParsedArgon2id({
    required this.version,
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
    required this.salt,
    required this.hash,
  });

  final int version;
  final int memoryKiB;
  final int iterations;
  final int parallelism;
  final List<int> salt;
  final List<int> hash;
}

class _ParsedPbkdf2 {
  const _ParsedPbkdf2({
    required this.iterations,
    required this.salt,
    required this.hash,
  });

  final int iterations;
  final List<int> salt;
  final List<int> hash;
}
