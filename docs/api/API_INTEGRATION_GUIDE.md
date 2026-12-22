# LingoTone AI Mobile — Core REST API Integration Guide

> **Base URL (Android Emulator):** `http://10.0.2.2:8080`
> **Base URL (Host Local / curl / Postman):** `http://127.0.0.1:8080`
> **Response Envelope:**
> - Thành công: `{ "success": true, "data": <object|array>, "message": "OK", "isFallback": false }`
> - Lỗi: `{ "success": false, "data": null, "message": "<mô tả>", "code": "<ERROR_CODE>" }`

---

## 1. Khởi chạy PostgreSQL & Backend Dart Local

1. Khởi động PostgreSQL 16 (Docker):
   ```powershell
   cd database
   docker compose up -d
   ```
2. Sao chép `backend/.env.example` thành `backend/.env` và cấu hình biến môi trường local (không commit `.env`).
3. Chạy Backend Shelf Server:
   ```powershell
   cd backend
   dart pub get
   dart run bin/server.dart
   ```
4. Kiểm tra health: `GET http://127.0.0.1:8080/health` -> HTTP `200` (`status: ok`, `db: up`).

---

## 2. Cấu hình Dio trong Flutter (`ISS-04`)

```dart
final dio = Dio(
  BaseOptions(
    baseUrl: const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://10.0.2.2:8080',
    ),
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    headers: {'Content-Type': 'application/json'},
  ),
);
// Gắn Bearer token cho các endpoint yêu cầu JWT:
// options.headers['Authorization'] = 'Bearer $accessToken';
```

---

## 3. Danh sách 21 Core REST APIs (`ISS-03`)

| # | Method | Endpoint | Auth | Request / Query | Response `data` | Issue liên quan |
|---|---|---|---|---|---|---|
| 1 | `GET` | `/api/v1/home/dashboard` | JWT | - | `{ displayName, xp, level, streak, wordsLearned, lessonsCompleted, totalLessons, courseProgressPercent, currentLesson, dailyMissions }` | ISS-14 (Hợp) |
| 2 | `GET` | `/api/v1/profile` | JWT | - | `{ id, email, displayName, authProvider, xp, level, streak }` | ISS-20 (Nhung) |
| 3 | `PUT` | `/api/v1/profile` | JWT | `{ displayName }` (1..100 chars, UTF-8) | `{ id, email, displayName, authProvider, xp, level, streak }` | ISS-20 (Nhung) |
| 4 | `GET` | `/api/v1/missions` | JWT | - | `List<{ missionKey, title, description, targetCount, currentCount, xpReward, isCompleted, isClaimed }>` | ISS-21 (Nhung) |
| 5 | `POST` | `/api/v1/missions/{missionKey}/claim` | JWT | Path `missionKey` | `{ xpAwarded, totalXp, level }` | ISS-21 (Nhung) |
| 6 | `GET` | `/api/v1/achievements` | JWT | - | `List<{ id, name, description, requiredXp, iconUrl, unlocked, unlockedAt }>` | ISS-21 (Nhung) |
| 7 | `GET` | `/api/v1/leaderboard` | JWT | `?period=weekly\|all_time` | `List<{ rank, displayName, xp, level, isCurrentUser }>` | ISS-22 (Nhung) |
| 8 | `GET` | `/api/v1/progress` | JWT | - | `{ completedLessons, totalLessons, wordsLearned, streak, weeklyXp, skillRadar }` | ISS-22 (Nhung) |
| 9 | `GET` | `/api/v1/hsk/levels` | Optional JWT | - | `List<{ level, totalLessons, completedLessons, totalWords }>` (1..6) | ISS-15 (Hợp) |
| 10 | `GET` | `/api/v1/lessons` | Optional JWT | `?hskLevel=1..6` | `List<{ id, title, description, orderIndex, hskLevel, imageUrl, isCompleted, completionPercent }>` | ISS-15 (Hợp), ISS-08 (Phát) |
| 11 | `GET` | `/api/v1/lessons/{id}` | Optional JWT | Path `id` | `{ lesson, isCompleted, vocabularies, grammarPoints, dialogues }` | ISS-16 (Hợp) |
| 12 | `POST` | `/api/v1/lessons/{id}/complete` | JWT | Path `id` | `{ xpEarned, totalXp, level }` (50 XP lần đầu, 0 XP lần sau) | ISS-16 (Hợp) |
| 13 | `GET` | `/api/v1/vocabularies` | Public | `?lessonId=&search=&page=1&pageSize=50` | `List<{ id, lessonId, chinese, pinyin, vietnamese }>` | ISS-16 (Hợp), ISS-08 (Phát) |
| 14 | `GET` | `/api/v1/grammar` | Public | `?lessonId=` | `List<{ id, lessonId, title, pattern, explanation, example, examplePinyin, exampleMeaning }>` | ISS-16 (Hợp) |
| 15 | `GET` | `/api/v1/dialogues` | Public | `?lessonId=` | `List<{ id, lessonId, title, lines }>` | ISS-16 (Hợp) |
| 16 | `GET` | `/api/v1/characters` | Public | `?search=&hsk=1..6&page=1&pageSize=20` | `{ items, page, pageSize, totalPages, totalItems }` | ISS-17 (Hợp) |
| 17 | `GET` | `/api/v1/characters/{hanzi}` | Public | Path `hanzi` (URL-encoded UTF-8) | `{ word, compounds }` | ISS-17 (Hợp) |
| 18 | `GET` | `/api/v1/quiz/arena` | JWT | - | `{ totalQuizzesTaken, totalXpEarned, completedLessonIds, lessonGroups }` | ISS-17 (Hợp), ISS-09 (Phát) |
| 19 | `GET` | `/api/v1/quiz/lesson/{lessonId}` | JWT | Path `lessonId` | `{ lessonId, lessonTitle, hskLevel, questions }` (ẩn `correctAnswer`) | ISS-17 (Hợp), ISS-09 (Phát) |
| 20 | `POST` | `/api/v1/quiz/submit` | JWT | `{ lessonId, answers: [{ questionId, selectedOption }], maxCombo }` | `{ correctCount, totalQuestions, xpGained, totalXp, level }` | ISS-17 (Hợp), ISS-09 (Phát) |
| 21a | `GET` | `/api/v1/srs/due` | JWT | - | `{ totalDue, cards }` | ISS-23 (Nhung), ISS-09 (Phát) |
| 21b | `POST` | `/api/v1/srs/review` | JWT | `{ cardId, rating }` (`0..3`) | `{ newLevel, nextReviewAt, xpGained, nextCard }` | ISS-23 (Nhung), ISS-09 (Phát) |

*(Lưu ý: Hệ thống có 22 route handler entries trên 21 nhóm tài nguyên khi tính cả `GET /srs/due` & `POST /srs/review` và `GET/PUT /profile`.)*

---

## 4. Pagination, Empty States & Error Codes
- **Pagination:** `page >= 1`, `1 <= pageSize <= 100` (vượt 100 trả `400 INVALID_PAGE_SIZE`).
- **Empty States:** Khi chưa import dữ liệu HSK vào PostgreSQL, các endpoint danh sách trả mảng rỗng `[]` (`totalItems: 0`, `currentLesson: null`) với HTTP `200`, không trả lỗi giả.
- **Error Codes chuẩn:**
  - `400`: `INVALID_HSK_LEVEL`, `INVALID_LESSON_ID`, `INVALID_PAGE_SIZE`, `INVALID_PERIOD`, `INVALID_RATING`, `INVALID_ANSWERS`, `MISSION_NOT_COMPLETED`
  - `401`: `UNAUTHORIZED` (thiếu/sai/hết hạn Bearer JWT — kể cả khi truyền token sai vào endpoint Optional JWT)
  - `403`: `FORBIDDEN` (IDOR/BOLA khi truy cập SRS card của user khác)
  - `404`: `LESSON_NOT_FOUND`, `CHARACTER_NOT_FOUND`, `SRS_CARD_NOT_FOUND`, `MISSION_NOT_FOUND`
  - `409`: `MISSION_ALREADY_CLAIMED`
  - `413` / `429` / `500` / `503`: `PAYLOAD_TOO_LARGE`, `RATE_LIMIT_EXCEEDED`, `INTERNAL_SERVER_ERROR`, `DATABASE_UNAVAILABLE`

---

## 5. Danh sách 8 AI Tutor REST APIs (`ISS-07`)

> Toàn bộ 8 endpoint `/api/v1/ai/*` đều **bắt buộc JWT Bearer**, có rate limiter riêng (`AI_RATE_LIMIT_MAX` / `AI_RATE_LIMIT_WINDOW_SEC`), không để lộ `GEMINI_API_KEY` ra client và trả `isFallback: true` + `fallbackReason` minh bạch (HTTP `200`, không giả mạo điểm/đánh giá thật) khi thiếu key hoặc Gemini lỗi sau retry `429`/`503`/timeout `15s`.

| # | Method | Endpoint | Auth | Request / Query | Response `data` chính (`isFallback: false`) | Issue liên quan |
|---|---|---|---|---|---|---|
| 1 | `GET` | `/api/v1/ai/roleplay/scenarios` | JWT | `?hskLevel=1..6` | `List<{ id, title, description, hskLevel, context, expectedDialogue }>` (trả danh sách mặc định kèm `isFallback: true` nếu bảng DB trống) | ISS-10 (Phát) |
| 2 | `POST` | `/api/v1/ai/roleplay/chat` | JWT | `{ scenarioId, message, history?, hskLevel? }` | `{ replyHanzi, replyPinyin, replyVietnamese, correction, suggestion, isCompleted }` | ISS-10 (Phát) |
| 3 | `POST` | `/api/v1/ai/roleplay/complete` | JWT | `{ scenarioId, turnsCompleted }` (`1..50`) | `{ scenarioId, turnsCompleted, xpEarned, totalXp, level }` (`10 XP/lượt`, tối đa `50 XP`, lưu PostgreSQL `users`) | ISS-10 (Phát) |
| 4 | `POST` | `/api/v1/ai/writing/evaluate` | JWT | `{ text, topic?, hskLevel? }` | `{ overallScore, scores: { grammar, vocabulary, coherence, naturalness }, correctedText, errors, upgradedVocabulary, feedback }` | ISS-11 (Phát) |
| 5 | `POST` | `/api/v1/ai/grammar/check` | JWT | `{ text, hskLevel? }` | `{ isCorrect, originalText, correction, explanation, issues }` *(chuẩn hóa đúng key `correction`)* | ISS-11 (Phát) |
| 6 | `POST` | `/api/v1/ai/hsk/estimate` | JWT | `{ sampleText, selfAssessedLevel?, vocabCount? }` | `{ estimatedLevel, confidence, strengths, weaknesses, nextSteps, summary }` | ISS-11 (Phát) |
| 7 | `POST` | `/api/v1/ai/hanzi/story` | JWT | `{ hanzi }` | `{ hanzi, pinyin, meaning, components, story, memoryTip }` | ISS-17 / AI |
| 8 | `POST` | `/api/v1/ai/career/roadmap` | JWT | `{ targetRole, currentHskLevel, weeklyHours?, goalTimelineMonths? }` | `{ targetRole, currentHskLevel, targetHskLevel, summary, milestones }` | ISS-11 (Phát) |

- **Mã lỗi AI bổ sung:** `INVALID_SCENARIO_ID`, `INVALID_MESSAGE`, `INVALID_HISTORY`, `INVALID_TURNS_COMPLETED`, `INVALID_TEXT`, `INVALID_SAMPLE_TEXT`, `INVALID_VOCAB_COUNT`, `INVALID_HANZI`, `INVALID_TARGET_ROLE`, `INVALID_WEEKLY_HOURS`, `INVALID_GOAL_TIMELINE_MONTHS`, `SCENARIO_NOT_FOUND` (`404`), `ROLEPLAY_XP_COOLDOWN` (`429`), `ROLEPLAY_XP_RATE_LIMITED` (`429`).
