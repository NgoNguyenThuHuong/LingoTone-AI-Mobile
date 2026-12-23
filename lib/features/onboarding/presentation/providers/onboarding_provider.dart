import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';

/// Persisted onboarding state and user study preferences.
class OnboardingState {
  const OnboardingState({
    this.isLoading = false,
    this.onboardingDone = true,
    this.selectedGoal = 'Giao tiếp hằng ngày',
    this.dailyMinutes = 15,
  });

  final bool isLoading;
  final bool onboardingDone;
  final String selectedGoal;
  final int dailyMinutes;

  OnboardingState copyWith({
    bool? isLoading,
    bool? onboardingDone,
    String? selectedGoal,
    int? dailyMinutes,
  }) {
    return OnboardingState(
      isLoading: isLoading ?? this.isLoading,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      selectedGoal: selectedGoal ?? this.selectedGoal,
      dailyMinutes: dailyMinutes ?? this.dailyMinutes,
    );
  }
}

/// Manages onboarding completion flag (`onboarding_done`) and study preferences.
class OnboardingController extends Notifier<OnboardingState> {
  static const String onboardingDoneKey = 'onboarding_done';
  static const String onboardingGoalKey = 'onboarding_goal';
  static const String onboardingMinutesKey = 'onboarding_minutes';

  @override
  OnboardingState build() => const OnboardingState();

  /// Loads `onboarding_done` and saved preferences from [LocalStorage].
  Future<void> loadStatus() async {
    state = state.copyWith(isLoading: true);
    final storage = ref.read(localStorageProvider);
    try {
      final doneRaw = await storage.readString(onboardingDoneKey);
      final goalRaw = await storage.readString(onboardingGoalKey);
      final minutesRaw = await storage.readString(onboardingMinutesKey);
      final parsedMinutes = int.tryParse(minutesRaw ?? '');

      state = state.copyWith(
        isLoading: false,
        onboardingDone: doneRaw == 'true',
        selectedGoal: (goalRaw != null && goalRaw.isNotEmpty)
            ? goalRaw
            : state.selectedGoal,
        dailyMinutes: (parsedMinutes != null && parsedMinutes > 0)
            ? parsedMinutes
            : state.dailyMinutes,
      );
    } catch (_) {
      state = state.copyWith(isLoading: false, onboardingDone: false);
    }
  }

  void selectGoal(String goal) {
    state = state.copyWith(selectedGoal: goal);
  }

  void selectDailyMinutes(int minutes) {
    state = state.copyWith(dailyMinutes: minutes);
  }

  /// Marks onboarding as completed and persists `onboarding_done = true`.
  Future<void> completeOnboarding() async {
    final storage = ref.read(localStorageProvider);
    try {
      await storage.writeString(onboardingDoneKey, 'true');
      await storage.writeString(onboardingGoalKey, state.selectedGoal);
      await storage.writeString(
        onboardingMinutesKey,
        state.dailyMinutes.toString(),
      );
    } catch (_) {
      // Allow user to proceed even if local storage write fails transiently.
    }
    state = state.copyWith(isLoading: false, onboardingDone: true);
  }
}

final onboardingControllerProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );
