import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/character/presentation/pages/character_detail_page.dart';
import 'package:lingotone_mobile/features/character/presentation/pages/character_search_page.dart';
import 'package:lingotone_mobile/features/character/presentation/providers/character_provider.dart';

const _sampleCharacter = CharacterEntry(
  id: 1,
  hanzi: '好',
  pinyin: 'hǎo',
  meaningEnglish: 'good',
  meaningVietnamese: 'tốt, khỏe',
  hskLevel: 1,
  radical: '女',
  strokeCount: 6,
  exampleChinese: '你好！',
  examplePinyin: 'Nǐ hǎo!',
  exampleVietnamese: 'Xin chào!',
);

class _FakeCharacterClient implements CharacterDictionaryClient {
  @override
  Future<List<CharacterEntry>> searchCharacters(String query) async {
    if (query.trim() == 'none') return const [];
    return const [_sampleCharacter];
  }

  @override
  Future<String> generateHanziStory(String hanzi) async {
    return 'Bộ 女 (nữ) đứng cạnh 子 (tử) tạo thành chữ 好 (tốt đẹp).';
  }
}

void main() {
  group('Issue #18 — Character Dictionary Widget Tests', () {
    testWidgets('CharacterSearchPage searches and navigates to detail', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            characterDictionaryClientProvider.overrideWithValue(
              _FakeCharacterClient(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CharacterSearchPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('好'), findsOneWidget);
      expect(find.text('tốt, khỏe'), findsOneWidget);

      await tester.tap(find.text('好'));
      await tester.pumpAndSettle();

      expect(find.text('Chữ 好'), findsOneWidget);
      expect(find.text('Bộ: 女'), findsOneWidget);
      expect(find.text('6 nét'), findsOneWidget);
    });

    testWidgets('CharacterDetailPage loads AI Hanzi story on button tap', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            characterDictionaryClientProvider.overrideWithValue(
              _FakeCharacterClient(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CharacterDetailPage(entry: _sampleCharacter),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Xem câu chuyện AI'), 200);
      await tester.tap(find.text('Xem câu chuyện AI'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Bộ 女 (nữ) đứng cạnh 子 (tử)'), findsOneWidget);
    });
  });
}
