import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth_debug/google_oauth_debug_page.dart';
import '../../shared/widgets/app_error_state.dart';
import '../../shared/widgets/app_scaffold.dart';
import '../../shared/widgets/route_placeholder_page.dart';
import 'app_routes.dart';

/// Listenable bridge so a single [GoRouter] instance reacts to [AuthState] changes.
class AuthRouterRefreshNotifier extends ChangeNotifier {
  AuthRouterRefreshNotifier(this._ref) {
    _sub = _ref.listen<AuthState>(
      authControllerProvider,
      (_, _) => notifyListeners(),
    );
  }

  final Ref _ref;
  late final ProviderSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = AuthRouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return createAppRouter(
    readAuthState: () => ref.read(authControllerProvider),
    refreshListenable: refreshNotifier,
  );
});

/// Builds the centralized [GoRouter] with Auth Guard and Material 3 navigation shell.
GoRouter createAppRouter({
  required AuthState Function() readAuthState,
  required Listenable refreshListenable,
  String initialLocation = AppRoutes.splash,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    redirect: (BuildContext context, GoRouterState state) {
      final authState = readAuthState();
      final location = state.matchedLocation;
      final isPublic = AppRoutes.isPublicPath(location);

      if (authState.status == AuthStatus.initializing) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (authState.status == AuthStatus.recoverableNetworkError &&
          !authState.isAuthenticated) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (!authState.isAuthenticated) {
        if (location == AppRoutes.splash) {
          return AppRoutes.login;
        }
        if (isPublic) return null;

        final safeFrom = AppRoutes.sanitizeRedirectTarget(state.uri.toString());
        if (safeFrom != null) {
          return '${AppRoutes.login}?from=${Uri.encodeQueryComponent(safeFrom)}';
        }
        return AppRoutes.login;
      }

      // Authenticated user must leave splash/login/register.
      if (location == AppRoutes.splash ||
          location == AppRoutes.login ||
          location == AppRoutes.register) {
        final from = AppRoutes.sanitizeRedirectTarget(
          state.uri.queryParameters['from'],
        );
        return from ?? AppRoutes.dashboard;
      }

      return null;
    },
    errorBuilder: (context, state) {
      final authState = readAuthState();
      return AppScaffold(
        title: 'Không tìm thấy trang',
        body: AppErrorState(
          title: '404 — Đường dẫn không tồn tại',
          message: 'Không tìm thấy trang: ${state.uri.path}',
          retryLabel: authState.isAuthenticated
              ? 'Về trang chủ'
              : 'Về đăng nhập',
          onRetry: () => context.go(
            authState.isAuthenticated ? AppRoutes.dashboard : AppRoutes.login,
          ),
        ),
      );
    },
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (_, _) => const AppSplashView()),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) =>
            const RoutePlaceholderPage(title: 'Onboarding', issueRef: 'ISS-19'),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (_, _) => const RoutePlaceholderPage(
          title: 'Đăng nhập',
          issueRef: 'ISS-13',
          subtitle:
              'Giao diện đăng nhập chính thức sẽ được triển khai ở ISS-13.',
        ),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (_, _) =>
            const RoutePlaceholderPage(title: 'Đăng ký', issueRef: 'ISS-13'),
      ),
      if (kDebugMode)
        GoRoute(
          path: AppRoutes.debugAuth,
          builder: (_, _) => const GoogleOAuthDebugPage(),
        ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _AppNavigationShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.dashboard,
                builder: (_, _) => const RoutePlaceholderPage(
                  title: 'Trang chủ Dashboard',
                  issueRef: 'ISS-14',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.lessons,
                builder: (_, _) => const RoutePlaceholderPage(
                  title: 'Bài học HSK',
                  issueRef: 'ISS-15',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.aiTutor,
                builder: (_, _) => const RoutePlaceholderPage(
                  title: 'Luyện tập & AI',
                  issueRef: 'ISS-09 / ISS-10',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.progress,
                builder: (_, _) => const RoutePlaceholderPage(
                  title: 'Tiến độ & Hồ sơ',
                  issueRef: 'ISS-20 / ISS-22',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.hskLevels,
        builder: (_, _) => const RoutePlaceholderPage(
          title: 'Lộ trình HSK 1–6',
          issueRef: 'ISS-15',
        ),
      ),
      GoRoute(
        path: AppRoutes.lessonDetail,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null || id <= 0) {
            return AppScaffold(
              title: 'Lỗi tham số',
              body: AppErrorState(
                title: 'Mã bài học không hợp lệ',
                message: 'ID bài học phải là số nguyên dương.',
                retryLabel: 'Về danh sách bài học',
                onRetry: () => context.go(AppRoutes.lessons),
              ),
            );
          }
          return RoutePlaceholderPage(
            title: 'Chi tiết bài học #$id',
            issueRef: 'ISS-16',
          );
        },
      ),
      GoRoute(
        path: AppRoutes.quiz,
        builder: (_, _) =>
            const RoutePlaceholderPage(title: 'Quiz Arena', issueRef: 'ISS-17'),
      ),
      GoRoute(
        path: AppRoutes.character,
        builder: (_, _) => const RoutePlaceholderPage(
          title: 'Từ điển Hán tự',
          issueRef: 'ISS-17',
        ),
      ),
      GoRoute(
        path: AppRoutes.srs,
        builder: (_, _) => const RoutePlaceholderPage(
          title: 'Ôn tập SRS Flashcards',
          issueRef: 'ISS-23',
        ),
      ),
      GoRoute(
        path: AppRoutes.missions,
        builder: (_, _) => const RoutePlaceholderPage(
          title: 'Nhiệm vụ hằng ngày',
          issueRef: 'ISS-21',
        ),
      ),
      GoRoute(
        path: AppRoutes.achievements,
        builder: (_, _) =>
            const RoutePlaceholderPage(title: 'Thành tựu', issueRef: 'ISS-21'),
      ),
      GoRoute(
        path: AppRoutes.leaderboard,
        builder: (_, _) => const RoutePlaceholderPage(
          title: 'Bảng xếp hạng',
          issueRef: 'ISS-22',
        ),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (_, _) => const RoutePlaceholderPage(
          title: 'Hồ sơ cá nhân',
          issueRef: 'ISS-20',
        ),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) =>
            const RoutePlaceholderPage(title: 'Cài đặt', issueRef: 'ISS-20'),
      ),
    ],
  );
}

class _AppNavigationShell extends StatelessWidget {
  const _AppNavigationShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Bài học',
          ),
          NavigationDestination(
            icon: Icon(Icons.psychology_outlined),
            selectedIcon: Icon(Icons.psychology),
            label: 'Luyện tập',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Tiến độ',
          ),
        ],
      ),
    );
  }
}
