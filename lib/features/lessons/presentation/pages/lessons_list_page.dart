import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/lesson_models.dart';
import '../../data/lessons_providers.dart';
import '../../data/lessons_repository.dart';

/// HSK 1–6 filterable and searchable lessons list screen (`ISS-15`).
class LessonsListPage extends ConsumerStatefulWidget {
  const LessonsListPage({super.key, this.initialHskLevel});

  final int? initialHskLevel;

  @override
  ConsumerState<LessonsListPage> createState() => _LessonsListPageState();
}

class _LessonsListPageState extends ConsumerState<LessonsListPage> {
  final _searchController = TextEditingController();
  late int? _selectedLevel;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    final level = widget.initialHskLevel;
    _selectedLevel = (level != null && level >= 1 && level <= 6) ? level : null;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncLessons = ref.watch(lessonsByLevelProvider(_selectedLevel));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bài học HSK'),
        actions: [
          IconButton(
            tooltip: 'Lộ trình HSK 1–6',
            icon: const Icon(Icons.route_outlined),
            onPressed: () => context.push(AppRoutes.hskLevels),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: AppTextField(
                label: 'Tìm kiếm bài học',
                hintText: 'Nhập tên hoặc chủ đề bài học...',
                controller: _searchController,
                prefixIcon: Icons.search,
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                onChanged: (value) => setState(() => _searchQuery = value),
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: FilterChip(
                      label: const Text('Tất cả'),
                      selected: _selectedLevel == null,
                      onSelected: (_) => setState(() => _selectedLevel = null),
                    ),
                  ),
                  for (var level = 1; level <= 6; level++)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: FilterChip(
                        label: Text('HSK $level'),
                        selected: _selectedLevel == level,
                        onSelected: (_) =>
                            setState(() => _selectedLevel = level),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Expanded(
              child: asyncLessons.when(
                loading: () =>
                    const AppLoading(message: 'Đang tải danh sách bài học...'),
                error: (error, _) => AppErrorState(
                  title: 'Không thể tải bài học',
                  message: error.toString(),
                  onRetry: () => ref
                      .read(lessonsByLevelProvider(_selectedLevel).notifier)
                      .refresh(),
                ),
                data: (lessons) {
                  final filtered = OnlineLessonsRepository.filterLessonsByQuery(
                    lessons,
                    _searchQuery,
                  );

                  if (filtered.isEmpty) {
                    return AppEmptyState(
                      title: _searchQuery.trim().isNotEmpty
                          ? 'Không tìm thấy bài học phù hợp'
                          : 'Chưa có bài học nào',
                      subtitle: _searchQuery.trim().isNotEmpty
                          ? 'Thử từ khóa khác hoặc chọn cấp độ HSK khác.'
                          : 'Danh sách bài học cho cấp độ này hiện đang trống.',
                      actionLabel: _searchQuery.trim().isNotEmpty
                          ? 'Xóa bộ lọc'
                          : 'Tải lại',
                      onAction: () {
                        if (_searchQuery.trim().isNotEmpty) {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _selectedLevel = null;
                          });
                        } else {
                          ref
                              .read(
                                lessonsByLevelProvider(_selectedLevel).notifier,
                              )
                              .refresh();
                        }
                      },
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () => ref
                        .read(lessonsByLevelProvider(_selectedLevel).notifier)
                        .refresh(),
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, index) =>
                          _LessonCard(lesson: filtered[index]),
                    ),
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

class _LessonCard extends StatelessWidget {
  const _LessonCard({required this.lesson});

  final LessonSummary lesson;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCompleted = lesson.isCompleted;

    return AppCard(
      onTap: () => context.push(AppRoutes.lessonDetailPath(lesson.id)),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: (isCompleted ? AppColors.success : AppColors.primary)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              '${lesson.orderIndex > 0 ? lesson.orderIndex : lesson.id}',
              style: theme.textTheme.titleMedium?.copyWith(
                color: isCompleted ? AppColors.success : AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _StatusBadge(
                      label: 'HSK ${lesson.hskLevel}',
                      color: AppColors.primary,
                    ),
                    _StatusBadge(
                      label: isCompleted ? 'Đã hoàn thành' : 'Chưa hoàn thành',
                      color: isCompleted
                          ? AppColors.success
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  lesson.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (lesson.description.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    lesson.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Icon(
            isCompleted ? Icons.check_circle : Icons.chevron_right,
            color: isCompleted
                ? AppColors.success
                : theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
