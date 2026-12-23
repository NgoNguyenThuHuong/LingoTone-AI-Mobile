# Hướng dẫn tích hợp `HandwritingCanvas` & Pronunciation (`ISS-12` → `ISS-17`)

Tài liệu tích hợp nhanh cho Bích Hợp (`ISS-17` — Từ điển Hán tự) để tái sử dụng trực tiếp widget luyện viết Hán tự và dữ liệu `/api/v1/characters/*` đã hoàn thiện ở `ISS-12`.

## 1. Nhúng `HandwritingCanvas` vào màn hình Chi tiết Hán tự (`ISS-17`)

```dart
import 'package:lingotone_mobile/features/character/presentation/widgets/handwriting_canvas.dart';

final canvasController = HandwritingCanvasController();

SizedBox(
  width: 280,
  height: 280,
  child: HandwritingCanvas(
    controller: canvasController,
    guideCharacter: '永',
    showGuide: true,
    onStrokeCountChanged: (count) {
      // Cập nhật bộ đếm số nét đã vẽ thực tế
    },
  ),
);

// Điều khiển:
canvasController.undo();  // Hoàn tác nét gần nhất
canvasController.clear(); // Xóa toàn bộ nét vẽ
```

## 2. Tái sử dụng Provider `/api/v1/characters/*`

```dart
import 'package:lingotone_mobile/features/pronunciation/data/pronunciation_providers.dart';

// Danh sách chữ Hán theo HSK & tìm kiếm:
final listAsync = ref.watch(
  practiceCharactersProvider(const CharacterPracticeQuery(hskLevel: 1, search: '你')),
);

// Chi tiết 1 chữ Hán + danh sách từ ghép:
final detailAsync = ref.watch(characterDetailProvider('好'));
```

## 3. Kiểm thử trên Android Emulator

- Đảm bảo Emulator có **Google Play Services / Google Speech Services** và đã bật **Virtual Microphone** trong *Extended Controls → Microphone*.
- Khi thử từ chối quyền `RECORD_AUDIO`, màn hình `PronunciationPracticePage` (`/ai-tutor/pronunciation`) sẽ hiển thị banner hướng dẫn rõ mà không crash.
