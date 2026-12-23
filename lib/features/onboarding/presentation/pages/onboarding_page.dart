import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../providers/onboarding_provider.dart';

/// 3-step onboarding flow for new Chinese language learners.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  static const int _totalSteps = 3;
  static const List<String> _goalOptions = [
    'Giao tiếp hằng ngày',
    'Luyện thi HSK',
    'Du lịch & Công việc',
  ];
  static const List<int> _minuteOptions = [10, 15, 30];

  late final PageController _pageController;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishOnboarding() async {
    await ref.read(onboardingControllerProvider.notifier).completeOnboarding();
  }

  Future<void> _goNext() async {
    if (_currentPage < _totalSteps - 1) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    await _finishOnboarding();
  }

  Future<void> _goPrevious() async {
    if (_currentPage > 0) {
      await _pageController.previousPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final onboardingState = ref.watch(onboardingControllerProvider);
    final theme = Theme.of(context);
    final isLastPage = _currentPage == _totalSteps - 1;

    return AppScaffold(
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Bước ${_currentPage + 1}/$_totalSteps',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                key: const Key('onboarding_skip_button'),
                onPressed: _finishOnboarding,
                child: const Text('Bỏ qua'),
              ),
            ],
          ),
          Expanded(
            child: PageView(
              key: const Key('onboarding_page_view'),
              controller: _pageController,
              onPageChanged: (index) {
                setState(() => _currentPage = index);
              },
              children: [
                _OnboardingInfoStep(
                  icon: Icons.record_voice_over_rounded,
                  badgeText: 'HSK 1 – 6',
                  title: 'Học tiếng Trung chuẩn ngữ điệu AI',
                  description: 'Làm quen thanh điệu, Pinyin và mẫu câu giao tiếp thực tế cùng gia sư AI phản hồi tức thì.',
                  accentColor: AppColors.primary,
                ),
                _OnboardingInfoStep(
                  icon: Icons.auto_awesome_rounded,
                  badgeText: 'SRS & Streak',
                  title: 'Ôn tập thông minh nhớ lâu hơn',
                  description: 'Flashcard lặp lại ngắt quãng (SRS), nhiệm vụ hằng ngày và bảng xếp hạng giúp duy trì thói quen học.',
                  accentColor: AppColors.secondary,
                ),
                _OnboardingPreferenceStep(
                  selectedGoal: onboardingState.selectedGoal,
                  dailyMinutes: onboardingState.dailyMinutes,
                  goalOptions: _goalOptions,
                  minuteOptions: _minuteOptions,
                  onSelectGoal: (goal) => ref
                      .read(onboardingControllerProvider.notifier)
                      .selectGoal(goal),
                  onSelectMinutes: (minutes) => ref
                      .read(onboardingControllerProvider.notifier)
                      .selectDailyMinutes(minutes),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_totalSteps, (index) {
              final active = index == _currentPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                width: active ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.primary
                      : theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
              );
            }),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              if (_currentPage > 0) ...[
                Expanded(
                  child: AppButton(
                    key: const Key('onboarding_back_button'),
                    label: 'Quay lại',
                    variant: AppButtonVariant.outlined,
                    onPressed: _goPrevious,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                flex: 2,
                child: AppButton(
                  key: const Key('onboarding_next_button'),
                  label: isLastPage ? 'Hoàn tất' : 'Tiếp tục',
                  icon: isLastPage ? Icons.check_rounded : Icons.arrow_forward,
                  onPressed: _goNext,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OnboardingInfoStep extends StatelessWidget {
  const _OnboardingInfoStep({
    required this.icon,
    required this.badgeText,
    required this.title,
    required this.description,
    required this.accentColor,
  });

  final IconData icon;
  final String badgeText;
  final String title;
  final String description;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                  ),
                  child: Icon(icon, size: 56, color: accentColor),
                ),
                const SizedBox(height: AppSpacing.lg),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                  child: Text(
                    badgeText,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  description,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OnboardingPreferenceStep extends StatelessWidget {
  const _OnboardingPreferenceStep({
    required this.selectedGoal,
    required this.dailyMinutes,
    required this.goalOptions,
    required this.minuteOptions,
    required this.onSelectGoal,
    required this.onSelectMinutes,
  });

  final String selectedGoal;
  final int dailyMinutes;
  final List<String> goalOptions;
  final List<int> minuteOptions;
  final ValueChanged<String> onSelectGoal;
  final ValueChanged<int> onSelectMinutes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: AppColors.goldAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppRadius.xl),
              ),
              child: const Icon(
                Icons.flag_rounded,
                size: 44,
                color: AppColors.goldAccent,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Thiết lập mục tiêu học tập',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Chọn mục tiêu và thời lượng mỗi ngày để LingoTone AI đồng hành cùng bạn.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Mục tiêu chính',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: goalOptions.map((goal) {
              final selected = goal == selectedGoal;
              return ChoiceChip(
                label: Text(goal),
                selected: selected,
                onSelected: (_) => onSelectGoal(goal),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Thời gian học mỗi ngày',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: minuteOptions.map((minutes) {
              final selected = minutes == dailyMinutes;
              return ChoiceChip(
                label: Text('$minutes phút/ngày'),
                selected: selected,
                onSelected: (_) => onSelectMinutes(minutes),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
