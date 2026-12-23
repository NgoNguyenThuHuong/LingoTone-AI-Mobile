import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/gamification_models.dart';
import '../providers/gamification_providers.dart';

/// Displays daily missions with progress bars and XP claim actions.
class DailyMissionsList extends ConsumerStatefulWidget {
  const DailyMissionsList({super.key});

  @override
  ConsumerState<DailyMissionsList> createState() => _DailyMissionsListState();
}

class _DailyMissionsListState extends ConsumerState<DailyMissionsList> {
  String? _claimingKey;

  Future<void> _claimMission(DailyMissionModel mission) async {
    setState(() => _claimingKey = mission.missionKey);
    try {
      await ref
          .read(gamificationRemoteDataSourceProvider)
          .claimMission(mission.missionKey);
      ref.invalidate(missionsProvider);
      ref.invalidate(profileProvider);
      if (mounted) {
        AppSnackBar.showInfo(
          context,
          'Đã nhận +${mission.xpReward} XP từ nhiệm vụ!',
        );
      }
    } on AppException catch (e) {
      if (mounted) AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (mounted) {
        AppSnackBar.showError(context, 'Không thể nhận thưởng lúc này.');
      }
    } finally {
      if (mounted) setState(() => _claimingKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final missionsAsync = ref.watch(missionsProvider);
    final theme = Theme.of(context);

    return missionsAsync.when(
      loading: () =>
          const AppLoading(message: 'Đang tải nhiệm vụ hằng ngày...'),
      error: (error, _) => AppErrorState(
        message: error is AppException
            ? error.message
            : 'Không thể tải danh sách nhiệm vụ.',
        onRetry: () => ref.invalidate(missionsProvider),
      ),
      data: (missions) {
        if (missions.isEmpty) {
          return const AppEmptyState(
            title: 'Chưa có nhiệm vụ hôm nay',
            subtitle: 'Quay lại sau để nhận nhiệm vụ mới.',
            icon: Icons.task_alt_outlined,
          );
        }

        return ListView.separated(
          itemCount: missions.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (context, index) {
            final mission = missions[index];
            final target = mission.targetCount <= 0 ? 1 : mission.targetCount;
            final progress = (mission.currentCount / target).clamp(0.0, 1.0);
            final isClaiming = _claimingKey == mission.missionKey;

            return AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          mission.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.goldAccent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: Text(
                          '+${mission.xpReward} XP',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: AppColors.goldAccent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    mission.description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.full),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        '${mission.currentCount}/${mission.targetCount}',
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    key: Key('claim_mission_${mission.missionKey}'),
                    label: mission.isClaimed
                        ? 'Đã nhận thưởng'
                        : mission.isCompleted
                        ? 'Nhận thưởng'
                        : 'Chưa hoàn thành',
                    isLoading: isClaiming,
                    isDisabled: !mission.isCompleted || mission.isClaimed,
                    variant: mission.isClaimed
                        ? AppButtonVariant.outlined
                        : AppButtonVariant.primary,
                    onPressed: () => _claimMission(mission),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
