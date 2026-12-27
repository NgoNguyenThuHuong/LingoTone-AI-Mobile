import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/routes/app_router.dart';
import 'package:lingotone_mobile/config/routes/app_routes.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/shared/widgets/route_placeholder_page.dart';
import 'package:lingotone_mobile/shared/widgets/shared_widgets.dart';
import 'package:material_ui/material_ui.dart';

class _TestAuthController extends AuthController {
  _TestAuthController(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;

  void setAuthState(AuthState next) => state = next;

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

void main() {
  group('Shared UI Components & Theme', () {
    testWidgets(
      'renders Loading, Empty, Error with retry, AppButton, AppTextField without overflow',
      (WidgetTester tester) async {
        var retried = false;
        var submitted = false;
        final formKey = GlobalKey<FormState>();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    children: [
                      const AppLoading(
                        message: 'Đang tải bài học tiếng Trung 汉语...',
                      ),
                      const AppEmptyState(
                        title: 'Chưa có từ vựng HSK',
                        subtitle: 'Dữ liệu đang chờ cập nhật.',
                      ),
                      AppErrorState(
                        message: 'Không thể tải dữ liệu.',
                        onRetry: () => retried = true,
                      ),
                      AppButton(
                        label: 'Đăng nhập',
                        onPressed: () => submitted = true,
                      ),
                      const AppButton(
                        label: 'Đang xử lý',
                        isLoading: true,
                        onPressed: null,
                      ),
                      const AppButton(
                        label: 'Vô hiệu hóa',
                        isDisabled: true,
                        onPressed: null,
                      ),
                      AppTextField(
                        label: 'Từ vựng tiếng Trung (汉字)',
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Không được để trống'
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.textContaining('汉语'), findsOneWidget);
        expect(find.text('Chưa có từ vựng HSK'), findsOneWidget);

        await tester.tap(find.text('Thử lại'));
        expect(retried, isTrue);

        await tester.tap(find.text('Đăng nhập'));
        expect(submitted, isTrue);

        expect(formKey.currentState!.validate(), isFalse);
        await tester.pump();
        expect(find.text('Không được để trống'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('GoRouter Auth Guard & Navigation Shell', () {
    testWidgets(
      'redirects unauthenticated to Login, authenticated to Dashboard shell, and handles unknown route',
      (WidgetTester tester) async {
        late _TestAuthController controller;
        final container = ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(() {
              controller = _TestAuthController(
                const AuthState(status: AuthStatus.unauthenticated),
              );
              return controller;
            }),
          ],
        );
        addTearDown(container.dispose);

        final router = container.read(appRouterProvider);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Unauthenticated cannot access protected /lessons -> redirected to /login
        router.go(AppRoutes.lessons);
        await tester.pumpAndSettle();
        expect(find.text('Đăng nhập'), findsWidgets);

        // Login -> redirects to intended /lessons inside Navigation Shell
        controller.setAuthState(
          const AuthState(
            status: AuthStatus.authenticated,
            user: AuthUserModel(
              id: 'u1',
              email: 'u1@lingotone.vn',
              displayName: 'Học viên',
              authProvider: 'local',
              xp: 0,
              level: 1,
              streak: 0,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Bài học HSK'), findsWidgets);
        expect(find.byType(NavigationBar), findsOneWidget);

        // Unknown route renders 404 AppErrorState cleanly
        router.go('/unknown-route-xyz');
        await tester.pumpAndSettle();
        expect(find.text('404 — Đường dẫn không tồn tại'), findsOneWidget);

        // Logout returns to Login without back stack to protected screen
        await controller.logout();
        await tester.pumpAndSettle();
        expect(find.text('Đăng nhập'), findsWidgets);
      },
    );
  });

  group('Responsive UI & Text Scaling', () {
    testWidgets(
      'renders Shared UI and RoutePlaceholderPage on 320x568 with 1.5x text scale without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(
                () => _TestAuthController(
                  const AuthState(status: AuthStatus.unauthenticated),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
              home: const RoutePlaceholderPage(
                title: 'Đăng nhập',
                issueRef: 'ISS-13',
                subtitle: 'Kiểm tra hiển thị trên màn hình nhỏ và cỡ chữ lớn.',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Đăng nhập'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
