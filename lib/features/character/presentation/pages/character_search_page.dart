import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../providers/character_provider.dart';
import 'character_detail_page.dart';

/// Hanzi dictionary search screen (`ISS-17`).
class CharacterSearchPage extends ConsumerStatefulWidget {
  const CharacterSearchPage({super.key});

  @override
  ConsumerState<CharacterSearchPage> createState() =>
      _CharacterSearchPageState();
}

class _CharacterSearchPageState extends ConsumerState<CharacterSearchPage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncResults = ref.watch(characterSearchProvider(_query));

    return Scaffold(
      appBar: AppBar(title: const Text('Từ điển Hán tự')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: AppTextField(
                label: 'Tìm chữ Hán, Pinyin hoặc nghĩa',
                hintText: 'Ví dụ: 好, hǎo, tốt...',
                controller: _searchController,
                prefixIcon: Icons.search,
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: asyncResults.when(
                loading: () =>
                    const AppLoading(message: 'Đang tra cứu từ điển Hán tự...'),
                error: (error, _) => AppErrorState(
                  title: 'Không thể tải từ điển Hán tự',
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(characterSearchProvider(_query)),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return const AppEmptyState(
                      title: 'Không tìm thấy chữ Hán phù hợp',
                      subtitle: 'Thử nhập chữ Hán, Pinyin hoặc nghĩa khác.',
                      icon: Icons.translate_outlined,
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      return AppCard(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CharacterDetailPage(entry: entry),
                          ),
                        ),
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                entry.hanzi,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${entry.pinyin} • HSK ${entry.hskLevel}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(color: AppColors.secondary),
                                  ),
                                  Text(
                                    entry.meaningVietnamese.isNotEmpty
                                        ? entry.meaningVietnamese
                                        : entry.meaningEnglish,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    'Bộ thủ: ${entry.radical} • ${entry.strokeCount} nét',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
