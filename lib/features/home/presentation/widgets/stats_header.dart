import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';

/// Displays key learner stats (Level, XP, Streak, WordsLearned) on Dashboard (`ISS-14`).
class StatsHeader extends StatelessWidget {
  const StatsHeader({
    super.key,
    required this.level,
    required this.xp,
    required this.streak,
    required this.wordsLearned,
  });

  final int level;
  final int xp;
  final int streak;
  final int wordsLearned;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        icon: Icons.military_tech_outlined,
        label: 'Cấp độ',
        value: 'Lv.$level',
        color: AppColors.primary,
      ),
      (
        icon: Icons.bolt_rounded,
        label: 'Kinh nghiệm',
        value: '$xp XP',
        color: AppColors.goldAccent,
      ),
      (
        icon: Icons.local_fire_department_outlined,
        label: 'Chuỗi ngày',
        value: '$streak ngày',
        color: AppColors.warning,
      ),
      (
        icon: Icons.menu_book_outlined,
        label: 'Từ đã học',
        value: '$wordsLearned từ',
        color: AppColors.secondary,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - AppSpacing.sm) / 2;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: items
              .map(
                (item) => SizedBox(
                  width: itemWidth,
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: item.color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(item.icon, color: item.color, size: 20),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}
