import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstract local storage contract for lightweight UI preferences.
abstract class LocalStorage {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<void> remove(String key);
}

/// Key-value storage backed by [FlutterSecureStorage] without SQLite.
class SecureLocalStorage implements LocalStorage {
  SecureLocalStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readString(String key) => _storage.read(key: key);

  @override
  Future<void> writeString(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> remove(String key) => _storage.delete(key: key);
}
