import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'lesson_models.dart';
import 'lessons_remote_data_source.dart';
import 'lessons_repository.dart';

/// Auth-scoped cache key derived from [authControllerProvider].
///
/// Watching this provider inside every lesson cache provider guarantees that
/// Riverpod automatically disposes and rebuilds all in-memory lesson caches
/// whenever the user logs out, session expires, or switches accounts.
final authCacheScopeProvider = Provider<String?>((ref) {
  return ref.watch(
    authControllerProvider.select(
      (state) => state.isAuthenticated ? state.user?.id : null,
    ),
  );
});

final lessonsRemoteDataSourceProvider = Provider<LessonsRemoteDataSource>((
  ref,
) {
  return LessonsRemoteDataSource(apiClient: ref.watch(dioApiClientProvider));
});

final lessonsRepositoryProvider = Provider<LessonsRepository>((ref) {
  return OnlineLessonsRepository(
    remoteDataSource: ref.watch(lessonsRemoteDataSourceProvider),
  );
});

/// In-memory cached HSK 1–6 level summaries (RAM-only, user-isolated).
class HskLevelsNotifier extends AsyncNotifier<List<HskLevelSummary>> {
  @override
  Future<List<HskLevelSummary>> build() async {
    // Rebuilds automatically when logged-in user changes or logs out.
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(lessonsRepositoryProvider);
    return repo.getHskLevels();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(lessonsRepositoryProvider);
      return repo.getHskLevels();
    });
  }
}

final hskLevelsProvider =
    AsyncNotifierProvider<HskLevelsNotifier, List<HskLevelSummary>>(
      HskLevelsNotifier.new,
      retry: (_, _) => null,
    );

/// In-memory cached lessons list by optional `hskLevel` (`1..6`, or `null` for all).
class LessonsByLevelNotifier extends AsyncNotifier<List<LessonSummary>> {
  LessonsByLevelNotifier(this.hskLevel);

  final int? hskLevel;

  @override
  Future<List<LessonSummary>> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(lessonsRepositoryProvider);
    return repo.getLessons(hskLevel: hskLevel);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(lessonsRepositoryProvider);
      return repo.getLessons(hskLevel: hskLevel);
    });
  }
}

final lessonsByLevelProvider =
    AsyncNotifierProvider.family<
      LessonsByLevelNotifier,
      List<LessonSummary>,
      int?
    >(LessonsByLevelNotifier.new, retry: (_, _) => null);

/// In-memory cached lesson detail (vocabularies, grammar, dialogues) by `lessonId`.
class LessonDetailNotifier extends AsyncNotifier<LessonDetail> {
  LessonDetailNotifier(this.lessonId);

  final int lessonId;

  @override
  Future<LessonDetail> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(lessonsRepositoryProvider);
    return repo.getLessonDetail(lessonId);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(lessonsRepositoryProvider);
      return repo.getLessonDetail(lessonId);
    });
  }
}

final lessonDetailProvider =
    AsyncNotifierProvider.family<LessonDetailNotifier, LessonDetail, int>(
      LessonDetailNotifier.new,
      retry: (_, _) => null,
    );

/// Query key for [vocabulariesProvider].
class VocabularyQuery {
  const VocabularyQuery({
    this.lessonId,
    this.search = '',
    this.page = 1,
    this.pageSize = 50,
  });

  final int? lessonId;
  final String search;
  final int page;
  final int pageSize;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VocabularyQuery &&
          lessonId == other.lessonId &&
          search.trim() == other.search.trim() &&
          page == other.page &&
          pageSize == other.pageSize;

  @override
  int get hashCode => Object.hash(lessonId, search.trim(), page, pageSize);
}

final vocabulariesProvider =
    FutureProvider.family<List<VocabularyItem>, VocabularyQuery>((
      ref,
      query,
    ) async {
      ref.watch(authCacheScopeProvider);
      final repo = ref.watch(lessonsRepositoryProvider);
      return repo.getVocabularies(
        lessonId: query.lessonId,
        search: query.search,
        page: query.page,
        pageSize: query.pageSize,
      );
    }, retry: (_, _) => null);

final grammarByLessonProvider =
    FutureProvider.family<List<GrammarPointItem>, int?>((ref, lessonId) async {
      ref.watch(authCacheScopeProvider);
      final repo = ref.watch(lessonsRepositoryProvider);
      return repo.getGrammar(lessonId: lessonId);
    }, retry: (_, _) => null);

final dialoguesByLessonProvider =
    FutureProvider.family<List<DialogueItem>, int?>((ref, lessonId) async {
      ref.watch(authCacheScopeProvider);
      final repo = ref.watch(lessonsRepositoryProvider);
      return repo.getDialogues(lessonId: lessonId);
    }, retry: (_, _) => null);

/// Handles `POST /api/v1/lessons/{id}/complete` with strict online-first integrity.
///
/// - Never reports fake completion or XP when the API call fails.
/// - On HTTP 2xx success, invalidates cached HSK summaries, lesson lists, and lesson detail.
class LessonCompletionController
    extends AsyncNotifier<LessonCompletionResult?> {
  @override
  Future<LessonCompletionResult?> build() async {
    ref.watch(authCacheScopeProvider);
    return null;
  }

  Future<LessonCompletionResult> completeLesson(int lessonId) async {
    state = const AsyncLoading();
    try {
      final repo = ref.read(lessonsRepositoryProvider);
      final result = await repo.completeLesson(lessonId);
      state = AsyncData(result);

      // Invalidate affected RAM caches so UI pulls fresh server completion state.
      ref.invalidate(hskLevelsProvider);
      ref.invalidate(lessonsByLevelProvider);
      ref.invalidate(lessonDetailProvider(lessonId));

      return result;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}

final lessonCompletionControllerProvider =
    AsyncNotifierProvider<LessonCompletionController, LessonCompletionResult?>(
      LessonCompletionController.new,
      retry: (_, _) => null,
    );

/// Explicitly invalidates all in-memory lesson caches in the current [Ref].
void invalidateAllLessonsCache(Ref ref) {
  ref.invalidate(hskLevelsProvider);
  ref.invalidate(lessonsByLevelProvider);
  ref.invalidate(lessonDetailProvider);
  ref.invalidate(vocabulariesProvider);
  ref.invalidate(grammarByLessonProvider);
  ref.invalidate(dialoguesByLessonProvider);
  ref.invalidate(lessonCompletionControllerProvider);
}
