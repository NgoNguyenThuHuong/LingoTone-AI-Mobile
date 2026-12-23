# SRS Core, Local Notification & Dynamic Quiz Engine Guide (`ISS-09`)

Tài liệu hướng dẫn tích hợp tầng **Practice Core** (`lib/features/srs/`, `lib/features/quiz/`, `lib/core/services/notification_service.dart`) dành cho:
- **Cẩm Nhung (`ISS-23`):** Màn hình Thẻ Flashcard SRS (`SrsFlashcardPage`, `FlashcardWidget`).
- **Bích Hợp (`ISS-17`):** Màn hình Quiz Arena & làm bài trắc nghiệm (`QuizArenaPage`, `QuizPlayPage`).

> **Nguyên tắc bắt buộc (Online-First V2):** Mọi provider đều tự động cô lập theo `authCacheScopeProvider` (xóa sạch cache RAM khi logout/đổi tài khoản), tắt auto-retry ngầm (`retry: (_, _) => null`) để lỗi hiện ngay `AppErrorState`, và không báo thành công/XP giả khi API thất bại.

---

## 1. Tích hợp SRS Flashcard cho Cẩm Nhung (`ISS-23`)

### 1.1. Providers chính (`lib/features/srs/data/srs_providers.dart`)
- `srsReviewSessionProvider` (`AsyncValue<SrsSessionState>`): quản lý thẻ hiện tại (`currentCard`), thanh tiến độ (`progress`), số thẻ đã ôn (`reviewedCount`), tổng XP nhận được (`totalXpGained`) và cờ `isAllDone`.
- `SrsScheduler.previewAllRatings(currentLevel: card.srsLevel)`: trả trước nhãn thời gian tiếng Việt (`10 phút`, `1 ngày`, `3 ngày`, `7 ngày`...) khớp 100% Backend cho 4 nút đánh giá (`SrsRating.again`, `hard`, `good`, `easy`).

### 1.2. Snippet sử dụng trong `SrsFlashcardPage`
```dart
final sessionAsync = ref.watch(srsReviewSessionProvider);

sessionAsync.when(
  loading: () => const AppLoading(message: 'Đang tải thẻ SRS...'),
  error: (err, _) => AppErrorState(
    message: err is AppException ? err.message : 'Không thể tải thẻ SRS.',
    onRetry: () => ref.read(srsReviewSessionProvider.notifier).refresh(),
  ),
  data: (session) {
    if (session.isAllDone) {
      return const AppEmptyState(
        title: 'Hoàn thành ôn tập!',
        subtitle: 'Bạn đã ôn hết thẻ SRS đến hạn hôm nay.',
      );
    }
    final card = session.currentCard!;
    final previews = SrsScheduler.previewAllRatings(currentLevel: card.srsLevel);
    // Khi người dùng bấm nút rating (SrsRating.again / hard / good / easy):
    // await ref.read(srsReviewSessionProvider.notifier).reviewCurrentCard(rating);
    // -> Tự gửi POST /api/v1/srs/review, lên lịch Local Notification theo nextReviewAt và chuyển nextCard.
  },
);
```

---

## 2. Tích hợp Quiz Arena & Quiz Play cho Bích Hợp (`ISS-17`)

### 2.1. Providers chính (`lib/features/quiz/data/quiz_providers.dart`)
- `quizArenaProvider` (`AsyncValue<QuizArenaSummary>`): tổng số bài đã làm, tổng XP, `completedLessonIds`, và `lessonGroups` theo HSK 1–6.
- `lessonQuizProvider(lessonId)` (`AsyncValue<LessonQuizPayload>`): danh sách câu hỏi (`A/B/C/D`, Backend ẩn `correctAnswer`).
- `quizSessionProvider(lessonId)` (`QuizSessionState`): lưu đáp án đang chọn (`selectedAnswers`), vị trí câu hỏi (`currentIndex`), `maxCombo`, và `submitResult`.

### 2.2. Snippet chọn đáp án & nộp bài trong `QuizPlayPage`
```dart
final quizAsync = ref.watch(lessonQuizProvider(lessonId));
final session = ref.watch(quizSessionProvider(lessonId));
final controller = ref.read(quizSessionProvider(lessonId).notifier);

// 1. Chọn đáp án A/B/C/D:
controller.selectOption(questionId: currentQuestion.id, option: 'A');

// 2. Nộp bài về Backend chấm điểm thật:
try {
  final result = await controller.submit();
  // result.correctCount, result.totalQuestions, result.xpGained, result.totalXp, result.level
  // quizArenaProvider đã tự động invalidate sau HTTP 2xx.
} on AppException catch (e) {
  if (!context.mounted) return;
  AppSnackbar.showError(context, e.message);
}
```

---

## 3. Tích hợp Local Notification (`NotificationService`)

- Sau khi ôn thẻ SRS thành công, `SrsReviewSessionNotifier` tự gọi `notificationService.scheduleSrsReviewReminder(nextReviewAt: result.nextReviewAt)`.
- Bật nhắc giữ Streak hằng ngày (ví dụ trong màn hình Settings `ISS-20`):
  ```dart
  final res = await ref
      .read(notificationServiceProvider)
      .scheduleDailyStreakReminder(hour: 20, minute: 0);
  if (!res.scheduled && context.mounted && res.message != null) {
    AppSnackbar.showInfo(context, res.message!);
  }
  ```
- Khi user đăng xuất (`authCacheScopeProvider` chuyển sang `null`), `notificationServiceProvider` tự động gọi `cancelAllReminders()`.

---

## 4. Override trong Widget Test
```dart
ProviderScope(
  overrides: [
    srsRepositoryProvider.overrideWithValue(fakeSrsRepo),
    quizRepositoryProvider.overrideWithValue(fakeQuizRepo),
    localNotificationAdapterProvider.overrideWithValue(fakeNotifAdapter),
  ],
  child: const MaterialApp(home: YourPage()),
);
```
