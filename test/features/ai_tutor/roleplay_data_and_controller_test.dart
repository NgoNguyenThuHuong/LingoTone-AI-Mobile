import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tutor_remote_data_source.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tutor_repository.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/roleplay_models.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/roleplay_providers.dart';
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

class _FakeAiTutorRepository implements AiTutorRepository {
  bool returnFallbackChat = false;
  bool failChat = false;
  bool failComplete = false;
  int completeCalls = 0;

  @override
  Future<AiEnvelopeResult<List<RoleplayScenario>>> getRoleplayScenarios({
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    return const AiEnvelopeResult(
      data: [
        RoleplayScenario(
          id: 1,
          title: 'Gọi cà phê',
          description: 'Luyện gọi đồ uống HSK 1',
          hskLevel: 1,
          context: 'Bạn là nhân viên quán cà phê.',
          expectedDialogue: '你好！请问你想喝什么？',
        ),
      ],
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<RoleplayAiReply>> sendRoleplayChat({
    required int scenarioId,
    required String message,
    required List<RoleplayHistoryTurn> history,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    if (failChat) {
      throw const AppException(
        'Không thể kết nối tới máy chủ.',
        type: AppErrorType.network,
      );
    }
    if (returnFallbackChat) {
      return const AiEnvelopeResult(
        data: RoleplayAiReply(
          replyHanzi: '不好意思，AI 导师暂时无法连接，请稍后再试。',
          replyPinyin: 'Bù hǎoyìsi, AI dǎoshī zànshí wúfǎ liánjiē.',
          replyVietnamese: 'Xin lỗi, trợ lý AI hiện tạm thời không khả dụng.',
          suggestion: '我要一杯咖啡。',
          isCompleted: false,
          fallbackReason: 'API_KEY_NOT_CONFIGURED',
          isFallback: true,
        ),
        isFallback: true,
        message: 'AI service unavailable; fallback response returned.',
      );
    }
    return const AiEnvelopeResult(
      data: RoleplayAiReply(
        replyHanzi: '好的，一杯热美式咖啡二十五块。',
        replyPinyin: 'Hǎo de, yì bēi rè Měishì kāfēi èrshíwǔ kuài.',
        replyVietnamese: 'Vâng, một ly Americano nóng giá 25 tệ.',
        correction: 'Bạn có thể nói thêm 请给我 để lịch sự hơn.',
        suggestion: '可以微信支付吗？',
        isCompleted: false,
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<RoleplayCompletionResult> completeRoleplay({
    required int scenarioId,
    required int turnsCompleted,
    CancelToken? cancelToken,
  }) async {
    completeCalls++;
    if (failComplete) {
      throw const AppException(
        'Vui lòng đợi trước khi nhận XP lại.',
        type: AppErrorType.rateLimited,
        code: 'ROLEPLAY_XP_COOLDOWN',
      );
    }
    return RoleplayCompletionResult(
      scenarioId: scenarioId,
      turnsCompleted: turnsCompleted,
      xpEarned: (turnsCompleted * 10).clamp(10, 50),
      totalXp: 120,
      level: 2,
    );
  }
}

void main() {
  group('Roleplay JSON Parsing & OnlineAiTutorRepository', () {
    test(
      'parses scenarios, live/fallback chat reply, and completion XP',
      () async {
        final storage = _InMemoryTokenStorage();
        await storage.saveSession(
          AuthSession(
            accessToken: 'jwt-ai',
            refreshToken: 'ref-ai',
            expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
            userId: 'u1',
            email: 'u1@example.test',
          ),
        );

        final adapter = _MockAdapter((options) async {
          switch (options.path) {
            case '/api/v1/ai/roleplay/scenarios':
              return _jsonResponse({
                'success': true,
                'isFallback': true,
                'message': 'Default roleplay scenarios returned.',
                'data': [
                  {
                    'id': 1,
                    'title': 'Gọi cà phê',
                    'description': 'HSK 1',
                    'hskLevel': 1,
                    'context': 'Quán cà phê',
                    'expectedDialogue': '你好！',
                  },
                ],
              });
            case '/api/v1/ai/roleplay/chat':
              return _jsonResponse({
                'success': true,
                'isFallback': false,
                'message': 'OK',
                'data': {
                  'replyHanzi': '你好！你想喝什么？',
                  'replyPinyin': 'Nǐ hǎo! Nǐ xiǎng hē shénme?',
                  'replyVietnamese': 'Xin chào! Bạn muốn uống gì?',
                  'correction': null,
                  'suggestion': '我要一杯咖啡。',
                  'isCompleted': false,
                },
              });
            case '/api/v1/ai/roleplay/complete':
              return _jsonResponse({
                'success': true,
                'isFallback': false,
                'message': 'Roleplay completed and XP awarded.',
                'data': {
                  'scenarioId': 1,
                  'turnsCompleted': 3,
                  'xpEarned': 30,
                  'totalXp': 80,
                  'level': 1,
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
        final repo = OnlineAiTutorRepository(
          remoteDataSource: AiTutorRemoteDataSource(apiClient: client),
        );

        final scenarios = await repo.getRoleplayScenarios(hskLevel: 1);
        expect(scenarios.isFallback, isTrue);
        expect(scenarios.data.single.title, 'Gọi cà phê');

        final chat = await repo.sendRoleplayChat(
          scenarioId: 1,
          message: '你好',
          history: const [],
        );
        expect(chat.isFallback, isFalse);
        expect(chat.data.replyHanzi, '你好！你想喝什么？');

        final completed = await repo.completeRoleplay(
          scenarioId: 1,
          turnsCompleted: 3,
        );
        expect(completed.xpEarned, 30);
        expect(completed.totalXp, 80);

        expect(
          () => repo.sendRoleplayChat(
            scenarioId: 1,
            message: '   ',
            history: const [],
          ),
          throwsA(
            isA<AppException>().having(
              (e) => e.code,
              'code',
              'INVALID_MESSAGE',
            ),
          ),
        );
      },
    );
  });

  group('RoleplayChatController', () {
    test('tracks live & fallback replies, saves real XP on complete, and resets on logout', () async {
      final fakeRepo = _FakeAiTutorRepository();
      final authCtrl = _MutableAuthController(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AuthUserModel(
            id: 'u-rp',
            email: 'rp@example.test',
            displayName: 'Roleplay User',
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
          aiTutorRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(
        roleplayChatControllerProvider(1),
        (_, _) {},
      );
      addTearDown(sub.close);

      final ctrl = container.read(roleplayChatControllerProvider(1).notifier);

      // 1. Live reply
      await ctrl.sendMessage(text: '我要一杯咖啡', hskLevel: 1);
      final afterLive = container.read(roleplayChatControllerProvider(1));
      expect(afterLive.messages, hasLength(2));
      expect(afterLive.hasFallbackResponse, isFalse);
      expect(afterLive.userTurnCount, 1);

      // 2. Network error reverts optimistic bubble (no fake reply)
      fakeRepo.failChat = true;
      await expectLater(
        () => ctrl.sendMessage(text: '多少钱？', hskLevel: 1),
        throwsA(isA<AppException>()),
      );
      expect(
        container.read(roleplayChatControllerProvider(1)).messages,
        hasLength(2),
      );

      // 3. Fallback reply sets hasFallbackResponse = true clearly
      fakeRepo
        ..failChat = false
        ..returnFallbackChat = true;
      await ctrl.sendMessage(text: '谢谢', hskLevel: 1);
      final afterFallback = container.read(roleplayChatControllerProvider(1));
      expect(afterFallback.hasFallbackResponse, isTrue);
      expect(afterFallback.fallbackBannerMessage, contains('Fallback'));
      expect(afterFallback.userTurnCount, 2);

      // 4. Complete session awards real XP from server
      final completion = await ctrl.completeSession();
      expect(completion.xpEarned, 20);
      expect(completion.totalXp, 120);
      expect(
        container.read(roleplayChatControllerProvider(1)).isCompleted,
        isTrue,
      );

      // 5. Logout clears session state
      await authCtrl.logout();
      expect(
        container.read(roleplayChatControllerProvider(1)).messages,
        isEmpty,
      );
    });
  });
}
