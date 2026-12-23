import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/roleplay_models.dart';
import '../../data/roleplay_providers.dart';

/// Practice & AI Roleplay Scenarios hub wired to `/ai-tutor` (`ISS-10`).
class RoleplayScenariosPage extends ConsumerStatefulWidget {
  const RoleplayScenariosPage({super.key});

  @override
  ConsumerState<RoleplayScenariosPage> createState() =>
      _RoleplayScenariosPageState();
}

class _RoleplayScenariosPageState extends ConsumerState<RoleplayScenariosPage> {
  int? _selectedHskLevel;

  @override
  Widget build(BuildContext context) {
    final scenariosAsync = ref.watch(
      roleplayScenariosProvider(_selectedHskLevel),
    );
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppScaffold(
      title: 'Luyện tập & AI Roleplay',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ActionChip(
                    avatar: const Icon(Icons.auto_fix_high_outlined, size: 18),
                    label: const Text('Writing Coach'),
                    onPressed: () => context.push(AppRoutes.aiWritingCoach),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ActionChip(
                    avatar: const Icon(Icons.spellcheck_outlined, size: 18),
                    label: const Text('Ngữ pháp'),
                    onPressed: () => context.push(AppRoutes.aiGrammarCheck),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ActionChip(
                    avatar: const Icon(Icons.analytics_outlined, size: 18),
                    label: const Text('Đánh giá HSK'),
                    onPressed: () => context.push(AppRoutes.aiHskEstimator),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ActionChip(
                    avatar: const Icon(Icons.route_outlined, size: 18),
                    label: const Text('Lộ trình nghề'),
                    onPressed: () => context.push(AppRoutes.aiCareerRoadmap),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ActionChip(
                    avatar: const Icon(Icons.mic_none_outlined, size: 18),
                    label: const Text('Luyện phát âm'),
                    onPressed: () => context.push(AppRoutes.pronunciation),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ActionChip(
                    avatar: const Icon(Icons.draw_outlined, size: 18),
                    label: const Text('Tập viết Hán tự'),
                    onPressed: () => context.push(AppRoutes.handwriting),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ActionChip(
                    avatar: const Icon(Icons.style_outlined, size: 18),
                    label: const Text('Ôn tập SRS'),
                    onPressed: () => context.push(AppRoutes.srs),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.quiz_outlined, size: 18),
                  label: const Text('Quiz Arena'),
                  onPressed: () => context.push(AppRoutes.quiz),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ChoiceChip(
                    label: const Text('Tất cả'),
                    selected: _selectedHskLevel == null,
                    onSelected: (_) => setState(() => _selectedHskLevel = null),
                  ),
                ),
                for (var level = 1; level <= 6; level++)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text('HSK $level'),
                      selected: _selectedHskLevel == level,
                      onSelected: (_) =>
                          setState(() => _selectedHskLevel = level),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: scenariosAsync.when(
              loading: () =>
                  const AppLoading(message: 'Đang tải kịch bản AI Roleplay...'),
              error: (err, _) => AppErrorState(
                message: err is AppException
                    ? err.message
                    : 'Không thể tải danh sách kịch bản Roleplay.',
                onRetry: () => ref
                    .read(roleplayScenariosProvider(_selectedHskLevel).notifier)
                    .refresh(),
              ),
              data: (envelope) {
                final scenarios = envelope.data;
                if (scenarios.isEmpty) {
                  return const AppEmptyState(
                    title: 'Chưa có kịch bản Roleplay',
                    subtitle:
                        'Hãy chọn cấp HSK khác hoặc kéo xuống để làm mới.',
                  );
                }

                return RefreshIndicator(
                  onRefresh: () => ref
                      .read(
                        roleplayScenariosProvider(_selectedHskLevel).notifier,
                      )
                      .refresh(),
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: scenarios.length + (envelope.isFallback ? 1 : 0),
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      if (envelope.isFallback && index == 0) {
                        return _FallbackInfoBanner(
                          message: 'Đang hiển thị kịch bản mẫu mặc định (isFallback = true) do bảng kịch bản trên máy chủ chưa có dữ liệu.',
                          colorScheme: colorScheme,
                          textTheme: textTheme,
                        );
                      }
                      final scenario =
                          scenarios[index - (envelope.isFallback ? 1 : 0)];
                      return _ScenarioCard(
                        scenario: scenario,
                        onTap: () => context.push(
                          AppRoutes.aiRoleplayChatPath(scenario.id),
                          extra: scenario,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FallbackInfoBanner extends StatelessWidget {
  const _FallbackInfoBanner({
    required this.message,
    required this.colorScheme,
    required this.textTheme,
  });

  final String message;
  final ColorScheme colorScheme;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colorScheme.tertiary),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            color: colorScheme.onTertiaryContainer,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onTertiaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScenarioCard extends StatelessWidget {
  const _ScenarioCard({required this.scenario, required this.onTap});

  final RoleplayScenario scenario;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  'HSK ${scenario.hskLevel}',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                Icons.chevron_right,
                color: colorScheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            scenario.title,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (scenario.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              scenario.description,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (scenario.expectedDialogue.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Mẫu: ${scenario.expectedDialogue}',
              style: textTheme.bodySmall?.copyWith(color: colorScheme.primary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
