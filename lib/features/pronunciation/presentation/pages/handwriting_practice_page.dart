import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../../ai_tutor/presentation/widgets/ai_tool_banners.dart';
import '../../../character/presentation/widgets/handwriting_canvas.dart';
import '../../data/pronunciation_models.dart';
import '../../data/pronunciation_providers.dart';

/// Interactive Chinese handwriting practice screen embedding [HandwritingCanvas]
/// and loading real character metadata from `/api/v1/characters/*` (`ISS-12`).
class HandwritingPracticePage extends ConsumerStatefulWidget {
  const HandwritingPracticePage({super.key, this.initialCharacter});

  final String? initialCharacter;

  @override
  ConsumerState<HandwritingPracticePage> createState() =>
      _HandwritingPracticePageState();
}

class _HandwritingPracticePageState
    extends ConsumerState<HandwritingPracticePage> {
  final _canvasController = HandwritingCanvasController();
  late final TtsService _ttsService;

  int? _selectedHskLevel = 1;
  bool _showGuide = true;
  int _drawnStrokes = 0;

  late String _activeCharacter;
  String _activePinyin = 'nǐ';
  String _activeMeaning = 'bạn, anh, chị';
  String _activeRadical = '亻';
  int _expectedStrokeCount = 7;

  @override
  void initState() {
    super.initState();
    _ttsService = ref.read(ttsServiceProvider);
    final initial = widget.initialCharacter?.trim();
    if (initial != null && initial.isNotEmpty) {
      _activeCharacter = String.fromCharCode(initial.runes.first);
      _activePinyin = '';
      _activeMeaning = '';
      _activeRadical = '';
      _expectedStrokeCount = 0;
    } else {
      _activeCharacter = '你';
    }
  }

  @override
  void dispose() {
    _ttsService.stop();
    _canvasController.dispose();
    super.dispose();
  }

  void _selectItem(CharacterPracticeItem item) {
    final ch = item.primaryCharacter;
    if (ch.isEmpty) return;
    _canvasController.clear();
    setState(() {
      _activeCharacter = ch;
      _activePinyin = item.pinyin;
      _activeMeaning = item.meaningVietnamese;
      _activeRadical = item.radical;
      _expectedStrokeCount = item.strokeCount;
      _drawnStrokes = 0;
    });
  }

  Future<void> _speakActive() async {
    final result = await _ttsService.speakChinese(_activeCharacter);
    if (!mounted) return;
    if (!result.spoken && result.message != null) {
      AppSnackBar.showInfo(context, result.message!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = CharacterPracticeQuery(hskLevel: _selectedHskLevel);
    final charsAsync = ref.watch(practiceCharactersProvider(query));
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppScaffold(
      title: 'Tập viết Hán tự',
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Text(
                          _activeCharacter,
                          style: textTheme.headlineMedium?.copyWith(
                            color: colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_activePinyin.isNotEmpty)
                              Text(
                                _activePinyin,
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (_activeMeaning.isNotEmpty)
                              Text(
                                _activeMeaning,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (_activeRadical.isNotEmpty ||
                                _expectedStrokeCount > 0)
                              Text(
                                [
                                  if (_activeRadical.isNotEmpty)
                                    'Bộ: $_activeRadical',
                                  if (_expectedStrokeCount > 0)
                                    '$_expectedStrokeCount nét',
                                ].join(' · '),
                                style: textTheme.labelSmall?.copyWith(
                                  color: colorScheme.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Nghe phát âm chữ $_activeCharacter',
                        icon: const Icon(Icons.volume_up_outlined),
                        onPressed: _speakActive,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 300,
                        maxHeight: 300,
                      ),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: HandwritingCanvas(
                          key: const Key('handwriting_practice_canvas'),
                          controller: _canvasController,
                          guideCharacter: _activeCharacter,
                          showGuide: _showGuide,
                          onStrokeCountChanged: (count) {
                            if (mounted) {
                              setState(() => _drawnStrokes = count);
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _expectedStrokeCount > 0
                        ? 'Số nét đã vẽ: $_drawnStrokes / $_expectedStrokeCount nét tham khảo'
                        : 'Số nét đã vẽ: $_drawnStrokes',
                    key: const Key('handwriting_stroke_counter'),
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      FilterChip(
                        label: Text(_showGuide ? 'Ẩn mẫu' : 'Hiện mẫu'),
                        selected: _showGuide,
                        onSelected: (val) => setState(() => _showGuide = val),
                      ),
                      OutlinedButton.icon(
                        onPressed: _drawnStrokes > 0
                            ? _canvasController.undo
                            : null,
                        icon: const Icon(Icons.undo, size: 18),
                        label: const Text('Hoàn tác'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _drawnStrokes > 0
                            ? _canvasController.clear
                            : null,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Xóa hết'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(title: 'Chọn chữ Hán để luyện viết'),
            const SizedBox(height: AppSpacing.xs),
            AiHskLevelSelector(
              label: 'Lọc theo HSK',
              selectedLevel: _selectedHskLevel,
              allowNull: true,
              nullLabel: 'Tất cả',
              onChanged: (level) => setState(() => _selectedHskLevel = level),
            ),
            const SizedBox(height: AppSpacing.sm),
            charsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: AppLoading(message: 'Đang tải danh sách chữ Hán...'),
              ),
              error: (err, _) => AppErrorState(
                message: err is AppException
                    ? err.message
                    : 'Không thể tải danh sách chữ Hán từ máy chủ.',
                onRetry: () => ref
                    .read(practiceCharactersProvider(query).notifier)
                    .refresh(),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return const AppEmptyState(
                    title: 'Không có chữ Hán phù hợp',
                    subtitle: 'Hãy thử chọn cấp HSK khác.',
                  );
                }
                return Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final item in page.items.take(18))
                      ChoiceChip(
                        label: Text(
                          '${item.primaryCharacter} (${item.pinyin})',
                        ),
                        selected: item.primaryCharacter == _activeCharacter,
                        onSelected: (_) => _selectItem(item),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
