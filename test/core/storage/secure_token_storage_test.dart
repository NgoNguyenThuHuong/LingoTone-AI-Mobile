import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';

class _FakeFlutterSecureStorage extends FlutterSecureStorage {
  _FakeFlutterSecureStorage({
    this.throwOnRead = false,
    this.throwOnWrite = false,
  });

  final bool throwOnRead;
  final bool throwOnWrite;
  final Map<String, String> store = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnRead) throw PlatformException(code: 'READ_ERR');
    return store[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnWrite) throw PlatformException(code: 'WRITE_ERR');
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    store.remove(key);
  }
}

void main() {
  group('SecureTokenStorage', () {
    test('saves, reads, updates, and clears AuthSession', () async {
      final fake = _FakeFlutterSecureStorage();
      final storage = SecureTokenStorage(storage: fake);

      expect(await storage.readSession(), isNull);

      const s1 = AuthSession(
        accessToken: 'acc-1',
        refreshToken: 'ref-1',
        userId: 'u-1',
        email: 'learner@lingotone.vn',
      );
      await storage.saveSession(s1);
      final read1 = await storage.readSession();
      expect(read1?.accessToken, 'acc-1');
      expect(read1?.refreshToken, 'ref-1');
      expect(await storage.readAccessToken(), 'acc-1');
      expect(await storage.readRefreshToken(), 'ref-1');

      const s2 = AuthSession(accessToken: 'acc-2', refreshToken: 'ref-2');
      await storage.saveSession(s2);
      expect(await storage.readAccessToken(), 'acc-2');

      await storage.clearSession();
      expect(await storage.readSession(), isNull);
    });

    test('clears corrupted JSON gracefully and returns null', () async {
      final fake = _FakeFlutterSecureStorage();
      fake.store['lingotone_auth_session_v1'] = '{not-valid-json';
      final storage = SecureTokenStorage(storage: fake);

      expect(await storage.readSession(), isNull);
      expect(fake.store, isEmpty);
    });

    test('maps storage failure to AppErrorType.storageFailure', () async {
      final storage = SecureTokenStorage(
        storage: _FakeFlutterSecureStorage(
          throwOnRead: true,
          throwOnWrite: true,
        ),
      );

      await expectLater(
        () => storage.readSession(),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.storageFailure,
          ),
        ),
      );
      await expectLater(
        () => storage.saveSession(
          const AuthSession(accessToken: 'a', refreshToken: 'r'),
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.storageFailure,
          ),
        ),
      );
    });
  });
}
