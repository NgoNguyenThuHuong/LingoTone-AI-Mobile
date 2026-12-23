import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tools_models.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tools_providers.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tools_repository.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tutor_remote_data_source.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/roleplay_models.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';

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

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _onFetch(options);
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

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

class _FakeAiToolsRepository implements AiToolsRepository {
  bool returnFallback = false;
  bool shouldFail = false;

  @override
  Future<AiEnvelopeResult<WritingEvaluationResult>> evaluateWriting({
    required String text,
    String? topic,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Không thể kết nối tới máy chủ.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return AiEnvelopeResult(
        data: WritingEvaluationResult(
          correctedText: text,
          feedback: 'AI tạm thời không khả dụng.',
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'API_KEY_NOT_CONFIGURED',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return const AiEnvelopeResult(
      data: WritingEvaluationResult(
        overallScore: 86,
        scores: WritingScores(
          grammar: 84,
          vocabulary: 88,
          coherence: 86,
          naturalness: 86,
        ),
        correctedText: '昨天我和朋友一起去公园散步，天气非常好。',
        errors: [
          WritingErrorItem(
            original: '昨天我和朋友去公园散步了天气很好',
            correction: '昨天我和朋友一起去公园散步，天气非常好。',
            explanation: 'Nên tách vế bằng dấu phẩy và thêm 一起 cho tự nhiên.',
          ),
        ],
        upgradedVocabulary: [
          UpgradedVocabItem(
            word: '风和日丽',
            pinyin: 'fēng hé rì lì',
            meaning: 'Gió nhẹ nắng đẹp',
            usage: '今天风和日丽，很适合散步。',
          ),
        ],
        feedback: 'Bố cục rõ ràng, câu ngắn gọn dễ hiểu.',
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<GrammarCheckResult>> checkGrammar({
    required String text,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Không thể kết nối tới máy chủ.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return AiEnvelopeResult(
        data: GrammarCheckResult(
          originalText: text,
          explanation: 'Chưa thể kiểm tra ngữ pháp do AI ngoại tuyến.',
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'UPSTREAM_TIMEOUT',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return AiEnvelopeResult(
      data: GrammarCheckResult(
        isCorrect: false,
        originalText: text,
        correction: '我昨天去图书馆看书了。',
        explanation: 'Trạng ngữ chỉ thời gian 昨天 nên đặt trước động từ 去.',
        issues: const [
          GrammarIssueItem(
            segment: '我去昨天图书馆',
            correction: '我昨天去图书馆',
            rule: 'Trật tự trạng ngữ thời gian',
            explanation: 'Thời gian đứng sau chủ ngữ và trước động từ.',
          ),
        ],
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<HskEstimateResult>> estimateHsk({
    required String sampleText,
    int? selfAssessedLevel,
    int? vocabCount,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Không thể kết nối tới máy chủ.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return const AiEnvelopeResult(
        data: HskEstimateResult(
          summary: 'Chưa thể ước lượng HSK do AI không khả dụng.',
          nextSteps: ['Thử gửi lại sau ít phút.'],
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'UPSTREAM_RATE_LIMITED',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return const AiEnvelopeResult(
      data: HskEstimateResult(
        estimatedLevel: 3,
        confidence: 0.82,
        strengths: ['Dùng đúng trợ từ 了 và câu phức đơn giản'],
        weaknesses: ['Cần mở rộng liên từ chỉ nguyên nhân - kết quả'],
        nextSteps: ['Luyện viết đoạn 100 chữ chủ đề HSK 3 hằng ngày'],
        summary: 'Trình độ hiện tại tương đương HSK 3 khá vững.',
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<CareerRoadmapResult>> generateCareerRoadmap({
    required String targetRole,
    required int currentHskLevel,
    int? weeklyHours,
    int? goalTimelineMonths,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Không thể kết nối tới máy chủ.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return AiEnvelopeResult(
        data: CareerRoadmapResult(
          targetRole: targetRole,
          currentHskLevel: currentHskLevel,
          summary: 'Chưa thể tạo lộ trình do AI tạm thời không khả dụng.',
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return AiEnvelopeResult(
      data: CareerRoadmapResult(
        targetRole: targetRole,
        currentHskLevel: currentHskLevel,
        targetHskLevel: 4,
        summary: 'Lộ trình 6 tháng nâng từ HSK 2 lên HSK 4 chuyên ngành.',
        milestones: const [
          CareerMilestone(
            phase: 'Giai đoạn 1: Nền tảng giao tiếp công sở',
            durationWeeks: 8,
            focus: 'Nắm vững cấu trúc email và trao đổi lịch làm việc.',
            topics: ['Giới thiệu dự án', 'Họp tiến độ'],
            keyVocabulary: ['项目', '进度', '合作'],
          ),
        ],
      ),
      isFallback: false,
      message: 'OK',
    );
  }
}

void main() {
  group('OnlineAiToolsRepository HTTP DTO parsing & validation', () {
    test(
      'parses live and fallback envelopes for all 4 AI endpoints cleanly',
      () async {
        final storage = _InMemoryTokenStorage();
        await storage.saveSession(
          AuthSession(
            accessToken: 'jwt-tools',
            refreshToken: 'ref-tools',
            expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
            userId: 'u-tools',
            email: 'tools@example.test',
          ),
        );

        var returnFallback = false;

        final adapter = _MockAdapter((options) async {
          switch (options.path) {
            case '/api/v1/ai/writing/evaluate':
              if (returnFallback) {
                return _jsonResponse({
                  'success': true,
                  'isFallback': true,
                  'message': 'Fallback',
                  'data': {
                    'overallScore': null,
                    'scores': null,
                    'correctedText': '我喜欢学中文',
                    'errors': [],
                    'upgradedVocabulary': [],
                    'feedback': 'AI tạm thời không khả dụng.',
                    'isEvaluated': false,
                    'fallbackReason': 'API_KEY_NOT_CONFIGURED',
                  },
                });
              }
              return _jsonResponse({
                'success': true,
                'isFallback': false,
                'message': 'OK',
                'data': {
                  'overallScore': 88,
                  'scores': {
                    'grammar': 85,
                    'vocabulary': 90,
                    'coherence': 88,
                    'naturalness': 89,
                  },
                  'correctedText': '我非常喜欢学习中文。',
                  'errors': [
                    {
                      'original': '我喜欢学中文',
                      'correction': '我非常喜欢学习中文。',
                      'explanation': 'Thêm dấu câu và từ nhấn mạnh.',
                    },
                  ],
                  'upgradedVocabulary': [
                    {
                      'word': '热爱',
                      'pinyin': 'rè ài',
                      'meaning': 'Yêu thích sâu sắc',
                      'usage': '我热爱学习中文。',
                    },
                  ],
                  'feedback': 'Bài viết tốt.',
                },
              });
            case '/api/v1/ai/grammar/check':
              if (returnFallback) {
                return _jsonResponse({
                  'success': true,
                  'isFallback': true,
                  'message': 'Fallback',
                  'data': {
                    'isCorrect': null,
                    'originalText': '我去昨天学校',
                    'correction': null,
                    'explanation': 'AI ngoại tuyến.',
                    'issues': [],
                    'isEvaluated': false,
                    'fallbackReason': 'UPSTREAM_TIMEOUT',
                  },
                });
              }
              return _jsonResponse({
                'success': true,
                'isFallback': false,
                'message': 'OK',
                'data': {
                  'isCorrect': false,
                  'originalText': '我去昨天学校',
                  'correction': '我昨天去学校了。',
                  'explanation': 'Sai vị trí trạng ngữ thời gian.',
                  'issues': [
                    {
                      'segment': '去昨天',
                      'correction': '昨天去',
                      'rule': 'Vị trí thời gian',
                      'explanation': 'Trạng ngữ thời gian đứng trước động từ.',
                    },
                  ],
                },
              });
            case '/api/v1/ai/hsk/estimate':
              if (returnFallback) {
                return _jsonResponse({
                  'success': true,
                  'isFallback': true,
                  'message': 'Fallback',
                  'data': {
                    'estimatedLevel': null,
                    'confidence': null,
                    'strengths': [],
                    'weaknesses': [],
                    'nextSteps': ['Thử lại sau.'],
                    'summary': 'Chưa thể ước lượng.',
                    'isEvaluated': false,
                    'fallbackReason': 'UPSTREAM_UNAVAILABLE',
                  },
                });
              }
              return _jsonResponse({
                'success': true,
                'isFallback': false,
                'message': 'OK',
                'data': {
                  'estimatedLevel': 4,
                  'confidence': 0.85,
                  'strengths': ['Từ vựng phong phú'],
                  'weaknesses': ['Ít dùng thành ngữ'],
                  'nextSteps': ['Ôn luyện HSK 4 đọc hiểu'],
                  'summary': 'Phù hợp trình độ HSK 4.',
                },
              });
            case '/api/v1/ai/career/roadmap':
              if (returnFallback) {
                return _jsonResponse({
                  'success': true,
                  'isFallback': true,
                  'message': 'Fallback',
                  'data': {
                    'targetRole': 'Xuất nhập khẩu',
                    'currentHskLevel': 2,
                    'targetHskLevel': null,
                    'summary': 'Chưa thể tạo lộ trình.',
                    'milestones': [],
                    'isEvaluated': false,
                    'fallbackReason': 'INVALID_AI_JSON',
                  },
                });
              }
              return _jsonResponse({
                'success': true,
                'isFallback': false,
                'message': 'OK',
                'data': {
                  'targetRole': 'Xuất nhập khẩu',
                  'currentHskLevel': 2,
                  'targetHskLevel': 4,
                  'summary': 'Lộ trình 6 tháng.',
                  'milestones': [
                    {
                      'phase': 'Chặng 1',
                      'durationWeeks': 6,
                      'focus': 'Thuật ngữ thương mại',
                      'topics': ['Báo giá', 'Vận đơn'],
                      'keyVocabulary': ['报价', '提单'],
                    },
                  ],
                },
              });
            default:
              return _jsonResponse({
                'success': false,
                'message': 'Not found',
              }, statusCode: 404);
          }
        });

        final client = DioApiClient(
          tokenStorage: storage,
          baseUrl: 'http://10.0.2.2:8080',
          environment: 'dev',
          httpClientAdapter: adapter,
        );
        final repo = OnlineAiToolsRepository(
          remoteDataSource: AiTutorRemoteDataSource(apiClient: client),
        );

        // Live responses
        final writing = await repo.evaluateWriting(
          text: '我喜欢学中文',
          topic: 'Sở thích',
          hskLevel: 2,
        );
        expect(writing.isFallback, isFalse);
        expect(writing.data.overallScore, 88);
        expect(writing.data.scores?.vocabulary, 90);
        expect(writing.data.upgradedVocabulary.single.word, '热爱');

        final grammar = await repo.checkGrammar(text: '我去昨天学校', hskLevel: 2);
        expect(grammar.isFallback, isFalse);
        expect(grammar.data.isCorrect, isFalse);
        expect(grammar.data.correction, '我昨天去学校了。');
        expect(grammar.data.issues.single.rule, 'Vị trí thời gian');

        final hsk = await repo.estimateHsk(
          sampleText: '我每天学习两个小时中文。',
          selfAssessedLevel: 3,
          vocabCount: 1200,
        );
        expect(hsk.isFallback, isFalse);
        expect(hsk.data.estimatedLevel, 4);
        expect(hsk.data.confidence, 0.85);

        final career = await repo.generateCareerRoadmap(
          targetRole: 'Xuất nhập khẩu',
          currentHskLevel: 2,
          weeklyHours: 6,
          goalTimelineMonths: 6,
        );
        expect(career.isFallback, isFalse);
        expect(career.data.targetHskLevel, 4);
        expect(career.data.milestones.single.keyVocabulary, ['报价', '提单']);

        // Fallback responses preserve null scores/levels transparently
        returnFallback = true;
        final writingFb = await repo.evaluateWriting(text: '我喜欢学中文');
        expect(writingFb.isFallback, isTrue);
        expect(writingFb.data.isEvaluated, isFalse);
        expect(writingFb.data.overallScore, isNull);
        expect(writingFb.data.scores, isNull);

        final grammarFb = await repo.checkGrammar(text: '我去昨天学校');
        expect(grammarFb.isFallback, isTrue);
        expect(grammarFb.data.isCorrect, isNull);
        expect(grammarFb.data.correction, isNull);

        final hskFb = await repo.estimateHsk(sampleText: '我学习中文。');
        expect(hskFb.isFallback, isTrue);
        expect(hskFb.data.estimatedLevel, isNull);

        final careerFb = await repo.generateCareerRoadmap(
          targetRole: 'Xuất nhập khẩu',
          currentHskLevel: 2,
        );
        expect(careerFb.isFallback, isTrue);
        expect(careerFb.data.targetHskLevel, isNull);
        expect(careerFb.data.milestones, isEmpty);

        // Input validation guards
        expect(
          () => repo.evaluateWriting(text: '   '),
          throwsA(
            isA<AppException>().having((e) => e.code, 'code', 'INVALID_TEXT'),
          ),
        );
        expect(
          () => repo.checkGrammar(text: '你好', hskLevel: 9),
          throwsA(
            isA<AppException>().having(
              (e) => e.code,
              'code',
              'INVALID_HSK_LEVEL',
            ),
          ),
        );
        expect(
          () => repo.estimateHsk(sampleText: '你好', vocabCount: -1),
          throwsA(
            isA<AppException>().having(
              (e) => e.code,
              'code',
              'INVALID_VOCAB_COUNT',
            ),
          ),
        );
        expect(
          () => repo.generateCareerRoadmap(
            targetRole: 'IT',
            currentHskLevel: 2,
            weeklyHours: 100,
          ),
          throwsA(
            isA<AppException>().having(
              (e) => e.code,
              'code',
              'INVALID_WEEKLY_HOURS',
            ),
          ),
        );
      },
    );
  });

  group('AI Tools Controllers lifecycle & auth isolation', () {
    test('handles live results, fallback notices, errors, and clears state on logout', () async {
      final fakeRepo = _FakeAiToolsRepository();
      final authCtrl = _MutableAuthController(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AuthUserModel(
            id: 'u-ai-tools',
            email: 'aitools@example.test',
            displayName: 'AI Tools Tester',
            authProvider: 'local',
            xp: 0,
            level: 1,
            streak: 0,
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          aiToolsRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final subW = container.listen(writingCoachControllerProvider, (_, _) {});
      final subG = container.listen(grammarCheckControllerProvider, (_, _) {});
      final subH = container.listen(hskEstimatorControllerProvider, (_, _) {});
      final subC = container.listen(careerRoadmapControllerProvider, (_, _) {});
      addDown() {
        subW.close();
        subG.close();
        subH.close();
        subC.close();
      }

      addTearDown(addDown);

      // Live calls
      await container
          .read(writingCoachControllerProvider.notifier)
          .evaluate(text: '昨天我去公园了', hskLevel: 3);
      expect(
        container.read(writingCoachControllerProvider).result?.overallScore,
        86,
      );
      expect(
        container.read(writingCoachControllerProvider).isFallback,
        isFalse,
      );

      await container
          .read(grammarCheckControllerProvider.notifier)
          .check(text: '我去昨天图书馆', hskLevel: 2);
      expect(
        container.read(grammarCheckControllerProvider).result?.correction,
        '我昨天去图书馆看书了。',
      );

      await container
          .read(hskEstimatorControllerProvider.notifier)
          .estimate(sampleText: '我学中文两年了');
      expect(
        container.read(hskEstimatorControllerProvider).result?.estimatedLevel,
        3,
      );

      await container
          .read(careerRoadmapControllerProvider.notifier)
          .generate(targetRole: 'Kỹ sư phần mềm', currentHskLevel: 2);
      expect(
        container.read(careerRoadmapControllerProvider).result?.milestones,
        hasLength(1),
      );

      // Fallback mode flags banner cleanly
      fakeRepo.returnFallback = true;
      await container
          .read(writingCoachControllerProvider.notifier)
          .evaluate(text: '测试');
      final fbState = container.read(writingCoachControllerProvider);
      expect(fbState.isFallback, isTrue);
      expect(fbState.fallbackBannerMessage, contains('GEMINI_API_KEY'));
      expect(fbState.result?.overallScore, isNull);

      // Network error sets errorMessage cleanly
      fakeRepo.shouldFail = true;
      await expectLater(
        () => container
            .read(grammarCheckControllerProvider.notifier)
            .check(text: '测试'),
        throwsA(isA<AppException>()),
      );
      expect(
        container.read(grammarCheckControllerProvider).errorMessage,
        isNotEmpty,
      );

      // Logout clears all 4 controllers via authCacheScopeProvider
      await authCtrl.logout();
      expect(container.read(writingCoachControllerProvider).result, isNull);
      expect(container.read(grammarCheckControllerProvider).result, isNull);
      expect(container.read(hskEstimatorControllerProvider).result, isNull);
      expect(container.read(careerRoadmapControllerProvider).result, isNull);
    });
  });
}
