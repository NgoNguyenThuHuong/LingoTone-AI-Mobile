/// Abstract local storage contract for preferences, tokens, and offline cache.
abstract class LocalStorage {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<void> remove(String key);
}
