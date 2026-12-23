import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/ai_tutor/data/roleplay_models.dart';
import '../../features/ai_tutor/presentation/pages/career_roadmap_page.dart';
import '../../features/ai_tutor/presentation/pages/grammar_check_page.dart';
import '../../features/ai_tutor/presentation/pages/hsk_estimator_page.dart';
import '../../features/ai_tutor/presentation/pages/roleplay_chat_page.dart';
import '../../features/ai_tutor/presentation/pages/roleplay_scenarios_page.dart';
import '../../features/ai_tutor/presentation/pages/writing_coach_page.dart';
import '../../features/auth/presentation/pages/forgot_password_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/register_page.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth_debug/google_oauth_debug_page.dart';
import '../../features/character/presentation/pages/character_search_page.dart';
import '../../features/quiz/presentation/pages/quiz_arena_page.dart';
import '../../features/quiz/presentation/pages/quiz_play_page.dart';
import '../../features/home/presentation/pages/achievements_page.dart';
import '../../features/home/presentation/pages/dashboard_page.dart';
import '../../features/home/presentation/pages/leaderboard_page.dart';
import '../../features/home/presentation/pages/missions_page.dart';
import '../../features/home/presentation/pages/profile_page.dart';
import '../../features/home/presentation/pages/settings_page.dart';
import '../../features/lessons/presentation/pages/hsk_levels_page.dart';
import '../../features/lessons/presentation/pages/lesson_detail_page.dart';
import '../../features/lessons/presentation/pages/lessons_list_page.dart';
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/onboarding/presentation/pages/splash_page.dart';
import '../../features/onboarding/presentation/providers/onboarding_provider.dart';
import '../../features/progress/presentation/pages/progress_page.dart';
import '../../features/pronunciation/presentation/pages/handwriting_practice_page.dart';
import '../../features/pronunciation/presentation/pages/pronunciation_practice_page.dart';
import '../../features/srs/presentation/pages/srs_flashcard_page.dart';
import '../../shared/widgets/app_error_state.dart';
import '../../shared/widgets/app_scaffold.dart';
import '../../shared/widgets/route_placeholder_page.dart';
import 'app_routes.dart';

/// Listenable bridge so a single [GoRouter] instance reacts to [AuthState] and [OnboardingState] changes.
class AuthRouterRefreshNotifier extends ChangeNotifier {
  AuthRouterRefreshNotifier(this._ref) {
    _authSub = _ref.listen<AuthState>(
      authControllerProvider,
      (_, _) => notifyListeners(),
    );
    _onboardingSub = _ref.listen<OnboardingState>(
      onboardingControllerProvider,
      (_, _) => notifyListeners(),
    );
  }

  final Ref _ref;
  late final ProviderSubscription<AuthState> _authSub;
  late final ProviderSubscription<OnboardingState> _onboardingSub;

  @override
  void dispose() {
    _authSub.close();
    _onboardingSub.close();
    super.dispose();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = AuthRouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return createAppRouter(
    readAuthState: () => ref.read(authControllerProvider),
    readOnboardingState: () => ref.read(onboardingControllerProvider),
    refreshListenable: refreshNotifier,
  );
});

/// Builds the centralized [GoRouter] with Auth Guard and Material 3 navigation shell.
GoRouter createAppRouter({
  required AuthState Function() readAuthState,
  OnboardingState Function()? readOnboardingState,
  required Listenable refreshListenable,
  String initialLocation = AppRoutes.splash,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    redirect: (BuildContext context, GoRouterState state) {
      final authState = readAuthState();
      final onboardingState =
          readOnboardingState?.call() ??
          const OnboardingState(isLoading: false, onboardingDone: true);
      final location = state.matchedLocation;
      final isPublic = AppRoutes.isPublicPath(location);

      if (authState.status == AuthStatus.initializing ||
          onboardingState.isLoading) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (authState.status == AuthStatus.recoverableNetworkError &&
          !authState.isAuthenticated) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (!authState.isAuthenticated) {
        if (!onboardingState.onboardingDone) {
          if (location == AppRoutes.splash) {
            return AppRoutes.onboarding;
          }
          if (isPublic) return null;
        } else if (location == AppRoutes.splash ||
            location == AppRoutes.onboarding) {
          return AppRoutes.login;
        }
        if (isPublic) return null;

        final safeFrom = AppRoutes.sanitizeRedirectTarget(state.uri.toString());
        if (safeFrom != null) {
          return '${AppRoutes.login}?from=${Uri.encodeQueryComponent(safeFrom)}';
        }
        return AppRoutes.login;
      }

      // Authenticated user must leave splash/onboarding/login/register.
      if (location == AppRoutes.splash ||
          location == AppRoutes.onboarding ||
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
      GoRoute(path: AppRoutes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingPage(),
      ),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginPage()),
      GoRoute(
        path: AppRoutes.register,
        builder: (_, _) => const RegisterPage(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordPage(),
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
                builder: (_, _) => const DashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.lessons,
                builder: (_, state) {
                  final rawLevel = state.uri.queryParameters['level'];
                  final level = rawLevel != null
                      ? int.tryParse(rawLevel)
                      : null;
                  return LessonsListPage(initialHskLevel: level);
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.aiTutor,
                builder: (_, _) => const RoleplayScenariosPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.progress,
                builder: (_, _) => const ProgressPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.hskLevels,
        builder: (_, _) => const HskLevelsPage(),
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
          return LessonDetailPage(lessonId: id);
        },
      ),
      GoRoute(path: AppRoutes.quiz, builder: (_, _) => const QuizArenaPage()),
      GoRoute(
        path: AppRoutes.quizLesson,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['lessonId'] ?? '');
          if (id == null || id <= 0) {
            return AppScaffold(
              title: 'Lỗi tham số',
              body: AppErrorState(
                title: 'Mã bài Quiz không hợp lệ',
                message: 'ID bài học phải là số nguyên dương.',
                retryLabel: 'Về Quiz Arena',
                onRetry: () => context.go(AppRoutes.quiz),
              ),
            );
          }
          return QuizPlayPage(lessonId: id);
        },
      ),
      GoRoute(path: AppRoutes.quiz, builder: (_, _) => const QuizArenaPage()),
      GoRoute(
        path: AppRoutes.character,
        builder: (_, _) => const CharacterSearchPage(),
      ),
      GoRoute(path: AppRoutes.srs, builder: (_, _) => const SrsFlashcardPage()),
      GoRoute(
        path: AppRoutes.aiRoleplayChat,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['scenarioId'] ?? '');
          if (id == null || id <= 0) {
            return AppScaffold(
              title: 'Lỗi tham số',
              body: AppErrorState(
                title: 'Mã kịch bản không hợp lệ',
                message: 'ID kịch bản Roleplay phải là số nguyên dương.',
                retryLabel: 'Về danh sách kịch bản',
                onRetry: () => context.go(AppRoutes.aiTutor),
              ),
            );
          }
          final extra = state.extra;
          return RoleplayChatPage(
            scenarioId: id,
            initialScenario: extra is RoleplayScenario ? extra : null,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.aiWritingCoach,
        builder: (_, _) => const WritingCoachPage(),
      ),
      GoRoute(
        path: AppRoutes.aiGrammarCheck,
        builder: (_, _) => const GrammarCheckPage(),
      ),
      GoRoute(
        path: AppRoutes.aiHskEstimator,
        builder: (_, _) => const HskEstimatorPage(),
      ),
      GoRoute(
        path: AppRoutes.aiCareerRoadmap,
        builder: (_, _) => const CareerRoadmapPage(),
      ),
      GoRoute(
        path: AppRoutes.pronunciation,
        builder: (_, _) => const PronunciationPracticePage(),
      ),
      GoRoute(
        path: AppRoutes.handwriting,
        builder: (_, state) {
          final extra = state.extra;
          return HandwritingPracticePage(
            initialCharacter: extra is String ? extra : null,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.missions,
        builder: (_, _) => const MissionsPage(),
      ),
      GoRoute(
        path: AppRoutes.achievements,
        builder: (_, _) => const AchievementsPage(),
      ),
      GoRoute(
        path: AppRoutes.leaderboard,
        builder: (_, _) => const LeaderboardPage(),
      ),
      GoRoute(path: AppRoutes.profile, builder: (_, _) => const ProfilePage()),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsPage(),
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
