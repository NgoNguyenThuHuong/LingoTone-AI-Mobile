import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lingotone_mobile/config/routes/app_routes.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/home/data/home_dashboard_models.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/dashboard_page.dart';
import 'package:lingotone_mobile/features/home/presentation/providers/home_dashboard_provider.dart';

class _TestDashboardNotifier extends HomeDashboardNotifier {
  _TestDashboardNotifier(this._loader);

  final Future<DashboardSummaryModel> Function() _loader;
  int refreshCalls = 0;

  @override
  Future<DashboardSummaryModel> build() => _loader();

  @override
  Future<void> refresh() async {
    refreshCalls++;
    state = const AsyncLoading();
    state = await AsyncValue.guard(_loader);
  }
}

DashboardSummaryModel _sampleDashboard({CurrentLessonSummary? lesson}) {
  return DashboardSummaryModel(
    displayName: 'Bích Hợp',
    xp: 350,
    level: 3,
    streak: 5,
    wordsLearned: 42,
    lessonsCompleted: 2,
    totalLessons: 6,
    courseProgressPercent: 33.3,
    currentLesson: lesson,
  );
}

void main() {
  group('Issue #15 — DashboardPage Widget Tests', () {
    testWidgets('renders loading state while fetching dashboard', (
      WidgetTester tester,
    ) async {
      final completer = Completer<DashboardSummaryModel>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeDashboardProvider.overrideWith(
              () => _TestDashboardNotifier(() => completer.future),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DashboardPage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Đang tải bảng điều khiển...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets(
      'renders StatsHeader, progress, currentLesson, and quick actions',
      (WidgetTester tester) async {
        final dto = _sampleDashboard(
          lesson: const CurrentLessonSummary(
            id: 3,
            title: 'Chào hỏi cơ bản',
            description: 'Làm quen câu chào hỏi tiếng Trung.',
            hskLevel: 1,
            orderIndex: 3,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homeDashboardProvider.overrideWith(
                () => _TestDashboardNotifier(() async => dto),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const DashboardPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Xin chào, Bích Hợp!'), findsOneWidget);
        expect(find.text('Lv.3'), findsOneWidget);
        expect(find.text('350 XP'), findsOneWidget);
        expect(find.text('5 ngày'), findsOneWidget);
        expect(find.text('42 từ'), findsOneWidget);
        expect(find.text('Đã hoàn thành 2/6 bài'), findsOneWidget);
        expect(find.text('33.3%'), findsOneWidget);
        expect(find.text('HSK 1 • Chào hỏi cơ bản'), findsOneWidget);
        expect(find.text('Học tiếp'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Lộ trình HSK'), 200);
        expect(find.text('Lộ trình HSK'), findsOneWidget);
        expect(find.text('Quiz Arena'), findsOneWidget);
        expect(find.text('Ôn tập SRS'), findsOneWidget);
        expect(find.text('AI Tutor'), findsOneWidget);
      },
    );

    testWidgets('renders empty state when all lessons are completed', (
      WidgetTester tester,
    ) async {
      final dto = _sampleDashboard(lesson: null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeDashboardProvider.overrideWith(
              () => _TestDashboardNotifier(() async => dto),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DashboardPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Bạn đã hoàn thành tất cả bài học hiện có!'),
        findsOneWidget,
      );
    });

    testWidgets('renders ErrorStateView and retries on tap', (
      WidgetTester tester,
    ) async {
      var shouldFail = true;
      late _TestDashboardNotifier notifier;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeDashboardProvider.overrideWith(() {
              notifier = _TestDashboardNotifier(() async {
                if (shouldFail) throw Exception('Mất kết nối máy chủ');
                return _sampleDashboard();
              });
              return notifier;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DashboardPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không thể tải Dashboard'), findsOneWidget);
      shouldFail = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(notifier.refreshCalls, 1);
      expect(find.text('Xin chào, Bích Hợp!'), findsOneWidget);
    });

    testWidgets('renders on 320x568 with 1.5x text scale without overflow', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeDashboardProvider.overrideWith(
              () => _TestDashboardNotifier(() async => _sampleDashboard()),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: const DashboardPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('supports pull-to-refresh and 4 quick action navigations', (
      WidgetTester tester,
    ) async {
      late _TestDashboardNotifier notifier;
      final dto = _sampleDashboard();
      final router = GoRouter(
        initialLocation: AppRoutes.dashboard,
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            builder: (_, _) => const DashboardPage(),
          ),
          GoRoute(
            path: AppRoutes.hskLevels,
            builder: (_, _) => const Scaffold(body: Text('HSK_ROUTE')),
          ),
          GoRoute(
            path: AppRoutes.quiz,
            builder: (_, _) => const Scaffold(body: Text('QUIZ_ROUTE')),
          ),
          GoRoute(
            path: AppRoutes.srs,
            builder: (_, _) => const Scaffold(body: Text('SRS_ROUTE')),
          ),
          GoRoute(
            path: AppRoutes.aiTutor,
            builder: (_, _) => const Scaffold(body: Text('AI_ROUTE')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeDashboardProvider.overrideWith(() {
              notifier = _TestDashboardNotifier(() async => dto);
              return notifier;
            }),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pull-to-refresh
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();
      expect(notifier.refreshCalls, 1);

      // Verify quick action routes
      for (final pair in [
        ('Lộ trình HSK', 'HSK_ROUTE'),
        ('Quiz Arena', 'QUIZ_ROUTE'),
        ('Ôn tập SRS', 'SRS_ROUTE'),
        ('AI Tutor', 'AI_ROUTE'),
      ]) {
        await tester.scrollUntilVisible(find.text(pair.$1), 200);
        await tester.tap(find.text(pair.$1));
        await tester.pumpAndSettle();
        expect(find.text(pair.$2), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
      }
    });
  });
}
