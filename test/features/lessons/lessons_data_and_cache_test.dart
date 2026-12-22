import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/providers/core_providers.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/lessons/data/lesson_models.dart';
import 'package:lingotone_mobile/features/lessons/data/lessons_providers.dart';
import 'package:lingotone_mobile/features/lessons/data/lessons_remote_data_source.dart';
import 'package:lingotone_mobile/features/lessons/data/lessons_repository.dart';
import 'package:lingotone_mobile/shared/widgets/shared_widgets.dart';
import 'package:material_ui/material_ui.dart';

class _InMemoryTokenStorage implements TokenStorage {
  AuthSession? _session;

  @override
  Future<void> clearSession() async => _session = null;

  @override
  Future<String?> readAccessToken() async => _session?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _session?.refreshToken;

  @override
  Future<AuthSession?> readSession() async => _session;

  @override
  Future<void> saveSession(AuthSession session) async => _session = session;
}

typedef _FetchFn = Future<ResponseBody> Function(
  RequestOptions options,
  Stream<Uint8List>? requestStream,
);

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._onFetch);

  final _FetchFn _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _onFetch(options, requestStream);
}

ResponseBody _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

class _MutableAuthController extends AuthController {
  _MutableAuthController(this._initial);

  final AuthState _initial;

  @override
  AuthState build() => _initial;

  void setAuth(AuthState next) => state = next;

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

AuthUserModel _user(String id) => AuthUserModel(
  id: id,
  email: '$id@example.test',
  displayName: 'User $id',
  authProvider: 'local',
  xp: 0,
  level: 1,
  streak: 0,
);

class _FakeLessonsRepository implements LessonsRepository {
  int hskCalls = 0;
  int lessonsCalls = 0;
  int detailCalls = 0;
  int completeCalls = 0;

  bool shouldFailLessons = false;
  bool failComplete = false;
  bool returnEmptyLessons = false;
  bool currentCompletedFlag = false;
  String activeTag = 'initial';

  @override
  Future<List<HskLevelSummary>> getHskLevels({CancelToken? cancelToken}) async {
    hskCalls++;
    return [
      HskLevelSummary(
        level: 1,
        totalLessons: 5,
        completedLessons: currentCompletedFlag ? 1 : 0,
        totalWords: 150,
      ),
    ];
  }

  @override
  Future<List<LessonSummary>> getLessons({
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    lessonsCalls++;
    if (shouldFailLessons) {
      throw const AppException(
        'Không thể kết nối tới máy chủ. Vui lòng kiểm tra mạng.',
        type: AppErrorType.network,
      );
    }
    if (returnEmptyLessons) {
      return const [];
    }
    return [
      LessonSummary(
        id: 10,
        title: 'Bài 1 ($activeTag)',
        description: 'Chào hỏi cơ bản',
        orderIndex: 1,
        hskLevel: hskLevel ?? 1,
        imageUrl: null,
        isCompleted: currentCompletedFlag,
        completionPercent: currentCompletedFlag ? 100 : 0,
      ),
    ];
  }

  @override
  Future<LessonDetail> getLessonDetail(
    int lessonId, {
    CancelToken? cancelToken,
  }) async {
    detailCalls++;
    return LessonDetail(
      lesson: LessonSummary(
        id: lessonId,
        title: 'Bài $lessonId ($activeTag)',
        description: 'Chi tiết bài học',
        orderIndex: 1,
        hskLevel: 1,
        imageUrl: null,
        isCompleted: currentCompletedFlag,
        completionPercent: currentCompletedFlag ? 100 : 0,
      ),
      isCompleted: currentCompletedFlag,
      vocabularies: const [
        VocabularyItem(
          id: 1,
          lessonId: 10,
          chinese: '你好',
          pinyin: 'nǐ hǎo',
          vietnamese: 'xin chào',
        ),
      ],
      grammarPoints: const [],
      dialogues: const [],
    );
  }

  @override
  Future<LessonCompletionResult> completeLesson(
    int lessonId, {
    CancelToken? cancelToken,
  }) async {
    completeCalls++;
    if (failComplete) {
      throw const AppException(
        'Không thể kết nối tới máy chủ. Vui lòng kiểm tra mạng.',
        type: AppErrorType.network,
      );
    }
    currentCompletedFlag = true;
    return const LessonCompletionResult(xpEarned: 50, totalXp: 50, level: 1);
  }

  @override
  Future<List<VocabularyItem>> getVocabularies({
    int? lessonId,
    String? search,
    int page = 1,
    int pageSize = 50,
    CancelToken? cancelToken,
  }) async => const [];

  @override
  Future<List<GrammarPointItem>> getGrammar({
    int? lessonId,
    CancelToken? cancelToken,
  }) async => const [];

  @override
  Future<List<DialogueItem>> getDialogues({
    int? lessonId,
    CancelToken? cancelToken,
  }) async => const [];
}

class _LessonsStateProbeWidget extends ConsumerWidget {
  const _LessonsStateProbeWidget({required this.hskLevel});

  final int? hskLevel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncLessons = ref.watch(lessonsByLevelProvider(hskLevel));
    return asyncLessons.when(
      loading: () => const AppLoading(message: 'Đang tải bài học...'),
      error: (err, _) => AppErrorState(
        message: err is AppException ? err.message : 'Lỗi tải dữ liệu.',
        onRetry: () =>
            ref.read(lessonsByLevelProvider(hskLevel).notifier).refresh(),
      ),
      data: (lessons) {
        if (lessons.isEmpty) {
          return const AppEmptyState(
            title: 'Chưa có bài học',
            subtitle: 'Danh sách trống.',
          );
        }
        return ListView(
          children: lessons.map((l) => ListTile(title: Text(l.title))).toList(),
        );
      },
    );
  }
}

void main() {
  group('LessonsRemoteDataSource & OnlineLessonsRepository', () {
    test('parses HSK levels, lessons, detail, vocab, grammar, dialogues & complete', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        AuthSession(
          accessToken: 'jwt-token',
          refreshToken: 'refresh-token',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
          userId: 'u1',
          email: 'u1@example.test',
        ),
      );

      final adapter = _MockAdapter((options, _) async {
        switch (options.path) {
          case '/api/v1/hsk/levels':
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': [
                {
                  'level': 1,
                  'totalLessons': 10,
                  'completedLessons': 3,
                  'totalWords': 150,
                },
              ],
            });
          case '/api/v1/lessons':
            expect(options.queryParameters['hskLevel'], 1);
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': [
                {
                  'id': 1,
                  'title': 'Bài 1: Xin chào',
                  'description': 'Giao tiếp cơ bản',
                  'orderIndex': 1,
                  'hskLevel': 1,
                  'imageUrl': null,
                  'isCompleted': false,
                  'completionPercent': 0,
                },
              ],
            });
          case '/api/v1/lessons/1':
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': {
                'lesson': {
                  'id': 1,
                  'title': 'Bài 1: Xin chào',
                  'description': 'Giao tiếp cơ bản',
                  'orderIndex': 1,
                  'hskLevel': 1,
                  'imageUrl': null,
                  'isCompleted': false,
                  'completionPercent': 0,
                },
                'isCompleted': false,
                'vocabularies': [
                  {
                    'id': 11,
                    'lessonId': 1,
                    'chinese': '你好',
                    'pinyin': 'nǐ hǎo',
                    'vietnamese': 'xin chào',
                  },
                ],
                'grammarPoints': [
                  {
                    'id': 21,
                    'lessonId': 1,
                    'title': 'Câu chào hỏi',
                    'pattern': '你好',
                    'explanation': 'Dùng khi gặp mặt',
                    'example': '你好！',
                    'examplePinyin': 'Nǐ hǎo!',
                    'exampleMeaning': 'Xin chào!',
                  },
                ],
                'dialogues': [
                  {
                    'id': 31,
                    'lessonId': 1,
                    'title': 'Hội thoại 1',
                    'lines': [
                      {
                        'id': 41,
                        'lineOrder': 1,
                        'speaker': 'A',
                        'hanzi': '你好！',
                        'pinyin': 'Nǐ hǎo!',
                        'meaningVi': 'Xin chào!',
                      },
                    ],
                  },
                ],
              },
            });
          case '/api/v1/lessons/1/complete':
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': {'xpEarned': 50, 'totalXp': 150, 'level': 2},
            });
          case '/api/v1/vocabularies':
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': [
                {
                  'id': 11,
                  'lessonId': 1,
                  'chinese': '谢谢',
                  'pinyin': 'xiè xie',
                  'vietnamese': 'cảm ơn',
                },
              ],
            });
          case '/api/v1/grammar':
          case '/api/v1/dialogues':
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': const <Map<String, dynamic>>[],
            });
          default:
            return _jsonResponse({
              'success': false,
              'message': 'Not found',
              'code': 'NOT_FOUND',
            }, statusCode: 404);
        }
      });

      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        environment: 'dev',
        httpClientAdapter: adapter,
      );
      final repo = OnlineLessonsRepository(
        remoteDataSource: LessonsRemoteDataSource(apiClient: client),
      );

      final levels = await repo.getHskLevels();
      expect(levels, hasLength(1));
      expect(levels.first.progressPercent, closeTo(0.3, 0.001));

      final lessons = await repo.getLessons(hskLevel: 1);
      expect(lessons, hasLength(1));
      expect(lessons.first.title, 'Bài 1: Xin chào');

      final detail = await repo.getLessonDetail(1);
      expect(detail.vocabularies.first.chinese, '你好');
      expect(detail.grammarPoints.first.title, 'Câu chào hỏi');
      expect(detail.dialogues.first.lines.first.hanzi, '你好！');

      final completion = await repo.completeLesson(1);
      expect(completion.xpEarned, 50);
      expect(completion.totalXp, 150);
      expect(completion.level, 2);

      final vocabs = await repo.getVocabularies(lessonId: 1, search: '谢谢');
      expect(vocabs.first.chinese, '谢谢');
      expect(await repo.getGrammar(lessonId: 1), isEmpty);
      expect(await repo.getDialogues(lessonId: 1), isEmpty);
    });

    test(
      'validates invalid parameters and surfaces network failures cleanly',
      () async {
        final adapter = _MockAdapter((options, _) async {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        });
        final client = DioApiClient(
          tokenStorage: _InMemoryTokenStorage(),
          baseUrl: 'http://10.0.2.2:8080',
          environment: 'dev',
          httpClientAdapter: adapter,
        );
        final repo = OnlineLessonsRepository(
          remoteDataSource: LessonsRemoteDataSource(apiClient: client),
        );

        expect(
          () => repo.getLessons(hskLevel: 7),
          throwsA(
            isA<AppException>().having(
              (e) => e.code,
              'code',
              'INVALID_HSK_LEVEL',
            ),
          ),
        );
        expect(
          () => repo.getLessonDetail(0),
          throwsA(
            isA<AppException>().having(
              (e) => e.type,
              'type',
              AppErrorType.badRequest,
            ),
          ),
        );
        await expectLater(
          () => repo.completeLesson(1),
          throwsA(
            isA<AppException>().having(
              (e) => e.type,
              'type',
              AppErrorType.network,
            ),
          ),
        );
      },
    );
  });

  group('Riverpod In-Memory Cache & Auth Isolation', () {
    test(
      'caches in RAM within session and refreshes only when requested',
      () async {
        final fakeRepo = _FakeLessonsRepository();
        final authCtrl = _MutableAuthController(
          AuthState(status: AuthStatus.authenticated, user: _user('user-a')),
        );
        final container = ProviderContainer(
          overrides: [
            authControllerProvider.overrideWith(() => authCtrl),
            lessonsRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        // Keep provider subscribed during session (mirrors active screen).
        final sub = container.listen(lessonsByLevelProvider(1), (_, _) {});
        addTearDown(sub.close);

        final first = await container.read(lessonsByLevelProvider(1).future);
        final second = await container.read(lessonsByLevelProvider(1).future);
        expect(first.first.title, 'Bài 1 (initial)');
        expect(second.first.title, 'Bài 1 (initial)');
        expect(fakeRepo.lessonsCalls, 1);

        fakeRepo.activeTag = 'refreshed';
        await container.read(lessonsByLevelProvider(1).notifier).refresh();
        final refreshed = container
            .read(lessonsByLevelProvider(1))
            .requireValue;
        expect(refreshed.first.title, 'Bài 1 (refreshed)');
        expect(fakeRepo.lessonsCalls, 2);
      },
    );

    test('isolates and wipes RAM cache immediately on logout, sessionExpired, or user switch', () async {
      final fakeRepo = _FakeLessonsRepository()
        ..activeTag = 'userA'
        ..currentCompletedFlag = true;
      final authCtrl = _MutableAuthController(
        AuthState(status: AuthStatus.authenticated, user: _user('user-a')),
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          lessonsRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(lessonsByLevelProvider(1), (_, _) {});
      addTearDown(sub.close);

      final userAData = await container.read(lessonsByLevelProvider(1).future);
      expect(userAData.first.isCompleted, isTrue);
      expect(userAData.first.title, 'Bài 1 (userA)');

      // User A logs out -> cache scope becomes null.
      fakeRepo
        ..activeTag = 'guest'
        ..currentCompletedFlag = false;
      await authCtrl.logout();
      final afterLogout = await container.read(
        lessonsByLevelProvider(1).future,
      );
      expect(afterLogout.first.isCompleted, isFalse);
      expect(afterLogout.first.title, 'Bài 1 (guest)');

      // User B logs in -> must fetch fresh data for User B, never User A cache.
      fakeRepo
        ..activeTag = 'userB'
        ..currentCompletedFlag = false;
      authCtrl.setAuth(
        AuthState(status: AuthStatus.authenticated, user: _user('user-b')),
      );
      final userBData = await container.read(lessonsByLevelProvider(1).future);
      expect(userBData.first.isCompleted, isFalse);
      expect(userBData.first.title, 'Bài 1 (userB)');
      expect(fakeRepo.lessonsCalls, 3);
    });

    test('completeLesson does not fake success on network failure and invalidates caches on 2xx', () async {
      final fakeRepo = _FakeLessonsRepository()..failComplete = true;
      final authCtrl = _MutableAuthController(
        AuthState(status: AuthStatus.authenticated, user: _user('user-a')),
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          lessonsRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final subHsk = container.listen(hskLevelsProvider, (_, _) {});
      final subList = container.listen(lessonsByLevelProvider(1), (_, _) {});
      final subDetail = container.listen(lessonDetailProvider(10), (_, _) {});
      addTearDown(() {
        subHsk.close();
        subList.close();
        subDetail.close();
      });

      await container.read(hskLevelsProvider.future);
      await container.read(lessonsByLevelProvider(1).future);
      await container.read(lessonDetailProvider(10).future);
      expect(fakeRepo.hskCalls, 1);
      expect(fakeRepo.lessonsCalls, 1);
      expect(fakeRepo.detailCalls, 1);

      // Failing API call must throw and MUST NOT invalidate or mark completed.
      await expectLater(
        () => container
            .read(lessonCompletionControllerProvider.notifier)
            .completeLesson(10),
        throwsA(isA<AppException>()),
      );
      expect(
        container.read(lessonDetailProvider(10)).requireValue.isCompleted,
        isFalse,
      );

      // Successful API call updates server state and invalidates cached providers.
      fakeRepo.failComplete = false;
      final result = await container
          .read(lessonCompletionControllerProvider.notifier)
          .completeLesson(10);
      expect(result.xpEarned, 50);

      final updatedHsk = await container.read(hskLevelsProvider.future);
      final updatedLessons = await container.read(
        lessonsByLevelProvider(1).future,
      );
      final updatedDetail = await container.read(
        lessonDetailProvider(10).future,
      );
      expect(updatedHsk.first.completedLessons, 1);
      expect(updatedLessons.first.isCompleted, isTrue);
      expect(updatedDetail.isCompleted, isTrue);
      expect(fakeRepo.hskCalls, 2);
      expect(fakeRepo.lessonsCalls, 2);
      expect(fakeRepo.detailCalls, 2);
    });

    test('core_providers exports apiClientProvider alias matching dioApiClientProvider', () {
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(_InMemoryTokenStorage()),
        ],
      );
      addTearDown(container.dispose);

      expect(
        identical(
          container.read(apiClientProvider),
          container.read(dioApiClientProvider),
        ),
        isTrue,
      );
    });
  });

  group('Widget States (Loading / Empty / Error + Retry / Data)', () {
    testWidgets(
      'handles network error without crash and recovers on Retry tap',
      (tester) async {
        final fakeRepo = _FakeLessonsRepository()..shouldFailLessons = true;
        final authCtrl = _MutableAuthController(
          AuthState(status: AuthStatus.authenticated, user: _user('user-w')),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(() => authCtrl),
              lessonsRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: _LessonsStateProbeWidget(hskLevel: 1)),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.byType(AppErrorState), findsOneWidget);
        expect(find.text('Thử lại'), findsOneWidget);

        fakeRepo.shouldFailLessons = false;
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(find.text('Bài 1 (initial)'), findsOneWidget);
      },
    );

    testWidgets(
      'renders AppEmptyState cleanly when backend returns empty list',
      (tester) async {
        final fakeRepo = _FakeLessonsRepository()..returnEmptyLessons = true;
        final authCtrl = _MutableAuthController(
          AuthState(
            status: AuthStatus.authenticated,
            user: _user('user-empty'),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(() => authCtrl),
              lessonsRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: _LessonsStateProbeWidget(hskLevel: 1)),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.byType(AppEmptyState), findsOneWidget);
        expect(find.text('Chưa có bài học'), findsOneWidget);
      },
    );
  });
}
