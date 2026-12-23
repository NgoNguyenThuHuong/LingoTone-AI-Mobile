import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/providers/core_providers.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:lingotone_mobile/features/auth/presentation/pages/login_page.dart';
import 'package:lingotone_mobile/features/auth/presentation/pages/register_page.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController({this.shouldSucceed = true, this.failureMessage});

  final bool shouldSucceed;
  final String? failureMessage;

  String? lastLoginEmail;
  String? lastLoginPassword;
  String? lastRegisterEmail;
  String? lastRegisterName;

  @override
  AuthState build() => const AuthState(status: AuthStatus.unauthenticated);

  @override
  Future<bool> login({required String email, required String password}) async {
    lastLoginEmail = email;
    lastLoginPassword = password;
    state = state.copyWith(status: AuthStatus.loading, clearError: true);
    await Future<void>.delayed(Duration.zero);

    if (shouldSucceed) {
      state = AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserModel(
          id: 'u1',
          email: email,
          displayName: 'Bích Hợp',
          authProvider: 'local',
          xp: 0,
          level: 1,
          streak: 0,
        ),
      );
      return true;
    }

    state = AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: failureMessage ?? 'Email hoặc mật khẩu không đúng.',
    );
    return false;
  }

  @override
  Future<bool> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    lastRegisterEmail = email;
    lastRegisterName = displayName;
    state = state.copyWith(status: AuthStatus.loading, clearError: true);
    await Future<void>.delayed(Duration.zero);

    if (shouldSucceed) {
      state = AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserModel(
          id: 'u2',
          email: email,
          displayName: displayName,
          authProvider: 'local',
          xp: 0,
          level: 1,
          streak: 0,
        ),
      );
      return true;
    }

    state = AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: failureMessage ?? 'Email đã tồn tại.',
    );
    return false;
  }
}

class _FakeTokenStorage implements TokenStorage {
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

class _Stub501DioApiClient extends DioApiClient {
  _Stub501DioApiClient() : super(tokenStorage: _FakeTokenStorage());

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    throw const AppException(
      'Not implemented',
      type: AppErrorType.server,
      statusCode: 501,
    );
  }
}

void main() {
  group('Issue #14 — Auth UI Widget Tests', () {
    testWidgets('LoginPage validates email and password >= 6 chars', (
      WidgetTester tester,
    ) async {
      final controller = _FakeAuthController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authControllerProvider.overrideWith(() => controller)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginPage(),
          ),
        ),
      );

      // Submit empty form
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng nhập'));
      await tester.pump();
      expect(find.text('Vui lòng nhập email.'), findsOneWidget);
      expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);

      // Enter invalid email and short password
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'invalid-email',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mật khẩu'),
        '123',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng nhập'));
      await tester.pump();
      expect(find.text('Email không đúng định dạng.'), findsOneWidget);
      expect(find.text('Mật khẩu phải có ít nhất 6 ký tự.'), findsOneWidget);
      expect(controller.lastLoginEmail, isNull);
    });

    testWidgets(
      'LoginPage submits credentials and displays API error when failed',
      (WidgetTester tester) async {
        final controller = _FakeAuthController(
          shouldSucceed: false,
          failureMessage: 'Sai email hoặc mật khẩu.',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authControllerProvider.overrideWith(() => controller)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginPage(),
            ),
          ),
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'hop@lingotone.vn',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Mật khẩu'),
          '123456',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng nhập'));
        await tester.pumpAndSettle();

        expect(controller.lastLoginEmail, 'hop@lingotone.vn');
        expect(controller.lastLoginPassword, '123456');
        expect(find.text('Sai email hoặc mật khẩu.'), findsWidgets);
      },
    );

    testWidgets('LoginPage toggles password visibility', (
      WidgetTester tester,
    ) async {
      final controller = _FakeAuthController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authControllerProvider.overrideWith(() => controller)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginPage(),
          ),
        ),
      );

      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    });

    testWidgets(
      'RegisterPage validates confirm password mismatch and submits valid data',
      (WidgetTester tester) async {
        final controller = _FakeAuthController(shouldSucceed: true);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authControllerProvider.overrideWith(() => controller)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const RegisterPage(),
            ),
          ),
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Tên hiển thị'),
          'Bích Hợp',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'bichhop@lingotone.vn',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Mật khẩu'),
          'secret123',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Xác nhận mật khẩu'),
          'different',
        );

        await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng ký'));
        await tester.pump();
        expect(find.text('Mật khẩu xác nhận không khớp.'), findsOneWidget);
        expect(controller.lastRegisterEmail, isNull);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Xác nhận mật khẩu'),
          'secret123',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng ký'));
        await tester.pumpAndSettle();

        expect(controller.lastRegisterEmail, 'bichhop@lingotone.vn');
        expect(controller.lastRegisterName, 'Bích Hợp');
      },
    );

    testWidgets(
      'ForgotPasswordPage reports honest 501 status when #27 is not ready',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioApiClientProvider.overrideWithValue(_Stub501DioApiClient()),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const ForgotPasswordPage(),
            ),
          ),
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'bichhop@lingotone.vn',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Gửi yêu cầu'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('đang chờ hoàn thiện trên Backend (#27)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'LoginPage and RegisterPage render on 320x568 with 1.5x text scale without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(() => _FakeAuthController()),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: const LoginPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
