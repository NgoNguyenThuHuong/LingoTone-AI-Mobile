import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingotone_backend/core/errors/api_exception.dart';
import 'package:lingotone_backend/modules/auth/google_token_verifier.dart';
import 'package:test/test.dart';

void main() {
  group('HttpGoogleTokenVerifier (with MockClient test double)', () {
    const clientId = 'test-google-client-id.apps.googleusercontent.com';

    test('returns GoogleIdentity when tokeninfo claims are valid', () async {
      final futureExp =
          (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'aud': clientId,
            'iss': 'https://accounts.google.com',
            'sub': 'google-sub-12345',
            'email': 'Learner@Gmail.com',
            'email_verified': 'true',
            'name': 'Lingo Learner',
            'exp': '$futureExp',
          }),
          200,
        );
      });

      final verifier = HttpGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: client,
      );
      final identity = await verifier.verifyIdToken('mock.id.token');

      expect(identity.sub, 'google-sub-12345');
      expect(identity.email, 'learner@gmail.com');
      expect(identity.emailVerified, isTrue);
      expect(identity.displayName, 'Lingo Learner');
    });

    test(
      'rejects token with mismatched audience or unverified email',
      () async {
        final futureExp =
            (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
        final client = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'aud': 'wrong-client-id',
              'iss': 'https://accounts.google.com',
              'sub': 'google-sub-1',
              'email': 'u@gmail.com',
              'email_verified': 'false',
              'exp': '$futureExp',
            }),
            200,
          );
        });

        final verifier = HttpGoogleTokenVerifier(
          expectedClientId: clientId,
          httpClient: client,
        );

        await expectLater(
          () => verifier.verifyIdToken('bad.token'),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
        );
      },
    );

    test('returns 503 when GOOGLE_CLIENT_ID is not configured', () async {
      final verifier = HttpGoogleTokenVerifier(
        expectedClientId: '',
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );

      await expectLater(
        () => verifier.verifyIdToken('any.token'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 503)),
      );
    });

    test('rejects expired Google ID token (exp in past)', () async {
      final pastExp =
          (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) - 60;
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'aud': clientId,
            'iss': 'https://accounts.google.com',
            'sub': 'google-sub-expired',
            'email': 'u@gmail.com',
            'email_verified': 'true',
            'exp': '$pastExp',
          }),
          200,
        );
      });

      final verifier = HttpGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: client,
      );

      await expectLater(
        () => verifier.verifyIdToken('expired.token'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.code, 'code', 'INVALID_GOOGLE_CLAIMS'),
        ),
      );
    });

    test(
      'rejects invalid Google ID token when tokeninfo returns 400',
      () async {
        final client = MockClient((_) async {
          return http.Response('{"error_description":"Invalid Value"}', 400);
        });

        final verifier = HttpGoogleTokenVerifier(
          expectedClientId: clientId,
          httpClient: client,
        );

        await expectLater(
          () => verifier.verifyIdToken('bad.token'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 401)
                .having((e) => e.code, 'code', 'INVALID_GOOGLE_TOKEN'),
          ),
        );
      },
    );

    test(
      'returns 503 when Google verification endpoint is unreachable',
      () async {
        final client = MockClient((_) async {
          throw Exception('Network error');
        });

        final verifier = HttpGoogleTokenVerifier(
          expectedClientId: clientId,
          httpClient: client,
        );

        await expectLater(
          () => verifier.verifyIdToken('any.token'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 503)
                .having(
                  (e) => e.code,
                  'code',
                  'GOOGLE_VERIFICATION_UNAVAILABLE',
                ),
          ),
        );
      },
    );
  });
}
