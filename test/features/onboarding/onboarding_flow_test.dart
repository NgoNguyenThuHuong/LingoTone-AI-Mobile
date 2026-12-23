import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/app.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/providers/core_providers.dart';
import 'package:lingotone_mobile/core/storage/local_storage.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:lingotone_mobile/features/onboarding/presentation/pages/splash_page.dart';

class _InMemoryLocalStorage implements LocalStorage {
  _InMemoryLocalStorage([Map<String, String>? initial])
    : _data = Map<String, String>.from(initial ?? {});

  final Map<String, String> _data;

  @override
  Future<String?> readString(String key) async => _data[key];

  @override
  Future<void> writeString(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }
}

class _EmptyTokenStorage implements TokenStorage {
  @override
  Future<void> clearSession() async {}

  @override
  Future<String?> readAccessToken() async => null;

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<AuthSession?> readSession() async => null;

  @override
  Future<void> saveSession(AuthSession session) async {}
}

class _RecoverableErrorAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.recoverableNetworkError,
    errorMessage: 'Mất kết nối tạm thời',
  );
}

void main() {
  group('Issue #20 — Splash & 3-step Onboarding', () {
    testWidgets('SplashPage displays LingoTone AI branding', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SplashPage(),
          ),
        ),
      );

      expect(find.text('LingoTone AI'), findsOneWidget);
      expect(find.text('语'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('SplashPage shows retry UI on recoverableNetworkError', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              _RecoverableErrorAuthController.new,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SplashPage(),
          ),
        ),
      );

      expect(find.text('Không thể kết nối máy chủ'), findsOneWidget);
      expect(find.text('Thử kết nối lại'), findsOneWidget);
    });

    testWidgets(
      'First launch routes Splash -> 3-step Onboarding -> Login and saves onboarding_done',
      (tester) async {
        final localStorage = _InMemoryLocalStorage();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localStorageProvider.overrideWithValue(localStorage),
              tokenStorageProvider.overrideWithValue(_EmptyTokenStorage()),
            ],
            child: const LingoToneApp(),
          ),
        );

        await tester.pumpAndSettle();

        // Step 1
        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(find.text('Bước 1/3'), findsOneWidget);
        expect(find.text('Học tiếng Trung chuẩn ngữ điệu AI'), findsOneWidget);

        // Next -> Step 2
        await tester.tap(find.byKey(const Key('onboarding_next_button')));
        await tester.pumpAndSettle();
        expect(find.text('Bước 2/3'), findsOneWidget);
        expect(find.text('Ôn tập thông minh nhớ lâu hơn'), findsOneWidget);

        // Next -> Step 3
        await tester.tap(find.byKey(const Key('onboarding_next_button')));
        await tester.pumpAndSettle();
        expect(find.text('Bước 3/3'), findsOneWidget);
        expect(find.text('Thiết lập mục tiêu học tập'), findsOneWidget);

        // Select preferences
        await tester.tap(find.text('Luyện thi HSK'));
        await tester.pump();
        await tester.tap(find.text('30 phút/ngày'));
        await tester.pump();

        // Complete -> Login
        await tester.tap(find.byKey(const Key('onboarding_next_button')));
        await tester.pumpAndSettle();

        expect(await localStorage.readString('onboarding_done'), 'true');
        expect(
          await localStorage.readString('onboarding_goal'),
          'Luyện thi HSK',
        );
        expect(await localStorage.readString('onboarding_minutes'), '30');
        expect(find.text('Đăng nhập'), findsWidgets);
      },
    );

    testWidgets('Skip button marks onboarding_done and navigates to Login', (
      tester,
    ) async {
      final localStorage = _InMemoryLocalStorage();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStorageProvider.overrideWithValue(localStorage),
            tokenStorageProvider.overrideWithValue(_EmptyTokenStorage()),
          ],
          child: const LingoToneApp(),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(OnboardingPage), findsOneWidget);

      await tester.tap(find.byKey(const Key('onboarding_skip_button')));
      await tester.pumpAndSettle();

      expect(await localStorage.readString('onboarding_done'), 'true');
      expect(find.text('Đăng nhập'), findsWidgets);
    });

    testWidgets(
      'Subsequent launch skips Onboarding when onboarding_done=true',
      (tester) async {
        final localStorage = _InMemoryLocalStorage({'onboarding_done': 'true'});

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localStorageProvider.overrideWithValue(localStorage),
              tokenStorageProvider.overrideWithValue(_EmptyTokenStorage()),
            ],
            child: const LingoToneApp(),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.byType(OnboardingPage), findsNothing);
        expect(find.text('Đăng nhập'), findsWidgets);
      },
    );
  });
}
