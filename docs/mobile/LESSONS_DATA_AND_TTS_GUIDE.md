# Lessons Online-First Data, Riverpod Cache & Chinese TTS Guide (`ISS-08`)

Tài liệu hướng dẫn tích hợp tầng dữ liệu bài học (`lib/features/lessons/data/*`) và dịch vụ phát âm tiếng Trung (`lib/core/services/tts_service.dart`) dành cho:
- **Bích Hợp:** `ISS-15` (Lộ trình HSK 1–6 & Danh sách Bài học), `ISS-16` (Chi tiết Bài học 3 Tab), `ISS-18` (Widget Tests).
- **Trường Phát:** `ISS-10` (AI Roleplay TTS), `ISS-12` (Luyện phát âm).

> **Nguyên tắc bắt buộc (V2 Online-First):** Không dùng SQLite/offline DB, không tạo `Dio()` riêng, không báo hoàn thành bài học / cộng XP giả khi API lỗi.

---

## 1. Các Riverpod Providers sẵn dùng (`lib/features/lessons/data/lessons_providers.dart`)

Tất cả provider đều tự động lắng nghe `authCacheScopeProvider` (theo dõi `authControllerProvider`): **khi user logout, hết hạn phiên hoặc đổi tài khoản, toàn bộ cache RAM sẽ tự động bị hủy và tải lại cho tài khoản mới**.

| Provider | Kiểu dữ liệu | API tương ứng |
|---|---|---|
| `hskLevelsProvider` | `AsyncValue<List<HskLevelSummary>>` | `GET /api/v1/hsk/levels` |
| `lessonsByLevelProvider(int? hskLevel)` | `AsyncValue<List<LessonSummary>>` | `GET /api/v1/lessons?hskLevel=...` |
| `lessonDetailProvider(int lessonId)` | `AsyncValue<LessonDetail>` | `GET /api/v1/lessons/{id}` |
| `vocabulariesProvider(VocabularyQuery)` | `AsyncValue<List<VocabularyItem>>` | `GET /api/v1/vocabularies` |
| `grammarByLessonProvider(int? lessonId)` | `AsyncValue<List<GrammarPointItem>>` | `GET /api/v1/grammar` |
| `dialoguesByLessonProvider(int? lessonId)` | `AsyncValue<List<DialogueItem>>` | `GET /api/v1/dialogues` |
| `lessonCompletionControllerProvider` | `AsyncValue<LessonCompletionResult?>` | `POST /api/v1/lessons/{id}/complete` |

---

## 2. Cách tích hợp cho `ISS-15` (Lộ trình HSK 1–6 & Danh sách Bài học)

```dart
final lessonsAsync = ref.watch(lessonsByLevelProvider(selectedHskLevel));

lessonsAsync.when(
  loading: () => const AppLoading(message: 'Đang tải danh sách bài học...'),
  error: (err, _) => AppErrorState(
    message: err is AppException ? err.message : 'Không thể tải danh sách bài học.',
    onRetry: () => ref.read(lessonsByLevelProvider(selectedHskLevel).notifier).refresh(),
  ),
  data: (lessons) {
    final filtered = OnlineLessonsRepository.filterLessonsByQuery(lessons, searchQuery);
    if (filtered.isEmpty) {
      return const AppEmptyState(
        title: 'Chưa có bài học phù hợp',
        subtitle: 'Hãy chọn cấp HSK khác hoặc kéo để làm mới.',
      );
    }
    return RefreshIndicator(
      onRefresh: () => ref.read(lessonsByLevelProvider(selectedHskLevel).notifier).refresh(),
      child: ListView.builder(...),
    );
  },
);
```

---

## 3. Cách tích hợp cho `ISS-16` (Chi tiết Bài học & Hoàn thành bài học)

### 3.1. Đọc chi tiết bài học (3 Tab: Từ vựng, Ngữ pháp, Hội thoại)
```dart
final detailAsync = ref.watch(lessonDetailProvider(lessonId));
// detail.vocabularies, detail.grammarPoints, detail.dialogues, detail.isCompleted
```

### 3.2. Gọi Hoàn thành bài học (chỉ báo thành công khi Backend trả HTTP 2xx)
```dart
try {
  final result = await ref
      .read(lessonCompletionControllerProvider.notifier)
      .completeLesson(lessonId);
  if (!context.mounted) return;
  AppSnackbar.showSuccess(
    context,
    result.xpEarned > 0
        ? 'Hoàn thành bài học! +${result.xpEarned} XP (Tổng: ${result.totalXp} XP)'
        : 'Bài học đã được hoàn thành trước đó.',
  );
} on AppException catch (e) {
  if (!context.mounted) return;
  AppSnackbar.showError(context, e.message);
}
```
> Sau khi `completeLesson(lessonId)` thành công, controller tự động invalidate `hskLevelsProvider`, `lessonsByLevelProvider` và `lessonDetailProvider(lessonId)`.

---

## 4. Cách sử dụng `TtsService` phát âm tiếng Trung (`ISS-16`, `ISS-10`, `ISS-12`)

```dart
final tts = ref.read(ttsServiceProvider);
final result = await tts.speakChinese(vocab.chinese);

if (!result.spoken && context.mounted && result.message != null) {
  AppSnackbar.showInfo(context, result.message!);
}
```

- Hỗ trợ tốc độ chậm/thường: `await tts.speakChinese(text, speechRate: 0.35);`
- Dừng đọc khi chuyển tab/thoát trang: `await tts.stop();`
- Khi Emulator hoặc máy thật thiếu voice `zh-CN`, `TtsService` **không crash** và trả `TtsSpeakResult(spoken: false, status: TtsAvailabilityStatus.missingChineseVoice, message: ...)`.

---

## 5. Hướng dẫn viết Widget Test (`ISS-18`)

Override `lessonsRepositoryProvider` và `ttsEngineAdapterProvider` trong `ProviderScope` (tuyệt đối không gọi mạng thật hoặc platform channel thật trong `flutter test`):

```dart
ProviderScope(
  overrides: [
    lessonsRepositoryProvider.overrideWithValue(fakeLessonsRepository),
    ttsEngineAdapterProvider.overrideWithValue(fakeTtsAdapter),
  ],
  child: const MaterialApp(home: YourPage()),
);
```
