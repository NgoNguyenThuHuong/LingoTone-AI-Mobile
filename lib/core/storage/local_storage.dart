/// Abstract local storage contract for lightweight UI preferences.
abstract class LocalStorage {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<void> remove(String key);
}
