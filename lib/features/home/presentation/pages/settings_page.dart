import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/app_spacing.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../providers/gamification_providers.dart';

/// Application settings screen for Light/Dark theme, sound effects, and version info.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final isDarkMode = themeMode == ThemeMode.dark;
    final soundEnabled = ref.watch(soundSettingsProvider);

    return AppScaffold(
      title: 'Cài đặt',
      body: ListView(
        children: [
          AppCard(
            child: Column(
              children: [
                SwitchListTile(
                  key: const Key('settings_dark_mode_switch'),
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: const Text('Chế độ tối (Dark Mode)'),
                  subtitle: const Text(
                    'Chuyển đổi giao diện Sáng / Tối ngay lập tức',
                  ),
                  value: isDarkMode,
                  onChanged: (enabled) {
                    ref
                        .read(themeModeProvider.notifier)
                        .setThemeMode(
                          enabled ? ThemeMode.dark : ThemeMode.light,
                        );
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  key: const Key('settings_sound_switch'),
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.volume_up_outlined),
                  title: const Text('Âm thanh & phát âm'),
                  subtitle: const Text('Bật/tắt hiệu ứng âm thanh khi ôn tập'),
                  value: soundEnabled,
                  onChanged: (enabled) {
                    ref
                        .read(soundSettingsProvider.notifier)
                        .setEnabled(enabled);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const AppCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline),
              title: Text('Phiên bản ứng dụng'),
              subtitle: Text('LingoTone AI Mobile v1.0.0'),
            ),
          ),
        ],
      ),
    );
  }
}
