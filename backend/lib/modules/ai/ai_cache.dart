import 'dart:collection';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';

class _CacheEntry {
  _CacheEntry({required this.value, required this.expiresAt});

  final Map<String, dynamic> value;
  final DateTime expiresAt;
}

/// Bounded in-memory TTL/LRU cache for AI JSON responses.
///
/// Personal AI endpoints MUST always use [userScopedKey] so cached AI outputs
/// are never shared across different users.
class AiResponseCache {
  AiResponseCache({
    this.ttl = const Duration(minutes: 15),
    this.maxEntries = 500,
    DateTime Function()? nowProvider,
  }) : _now = nowProvider ?? (() => DateTime.now().toUtc());

  final Duration ttl;
  final int maxEntries;
  final DateTime Function() _now;
  final LinkedHashMap<String, _CacheEntry> _entries =
      LinkedHashMap<String, _CacheEntry>();

  static final Sha256 _sha256 = Sha256();

  int get length => _entries.length;

  /// Builds a per-user isolated cache key (`u:<userId>:<namespace>:<sha256>`).
  static Future<String> userScopedKey({
    required String userId,
    required String namespace,
    required Object payload,
  }) async {
    final digest = await _hashPayload(payload);
    return 'u:$userId:$namespace:$digest';
  }

  /// Builds a shared non-personal cache key (`g:<namespace>:<sha256>`).
  static Future<String> sharedKey({
    required String namespace,
    required Object payload,
  }) async {
    final digest = await _hashPayload(payload);
    return 'g:$namespace:$digest';
  }

  Map<String, dynamic>? get(String key) {
    final entry = _entries.remove(key);
    if (entry == null) return null;

    if (!_now().isBefore(entry.expiresAt)) {
      return null;
    }

    // Re-insert at tail to preserve LRU ordering.
    _entries[key] = entry;
    return _deepCopyMap(entry.value);
  }

  void set(String key, Map<String, dynamic> value) {
    if (maxEntries <= 0) return;

    _entries.remove(key);
    while (_entries.length >= maxEntries) {
      _entries.remove(_entries.keys.first);
    }

    _entries[key] = _CacheEntry(
      value: _deepCopyMap(value),
      expiresAt: _now().add(ttl),
    );
  }

  void clear() => _entries.clear();

  static Future<String> _hashPayload(Object payload) async {
    final normalized = _canonicalize(payload);
    final bytes = utf8.encode(jsonEncode(normalized));
    final hash = await _sha256.hash(bytes);
    final sb = StringBuffer();
    for (final b in hash.bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static Object? _canonicalize(Object? value) {
    if (value is Map) {
      final sortedKeys = value.keys.map((k) => k.toString()).toList()..sort();
      return {for (final k in sortedKeys) k: _canonicalize(value[k])};
    }
    if (value is List) {
      return value.map(_canonicalize).toList();
    }
    if (value is String) {
      return value.trim();
    }
    return value;
  }

  static Map<String, dynamic> _deepCopyMap(Map<String, dynamic> source) {
    return jsonDecode(jsonEncode(source)) as Map<String, dynamic>;
  }
}
