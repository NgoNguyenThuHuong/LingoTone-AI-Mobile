import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config/app_config.dart';
import 'config/routes/app_router.dart';
import 'config/theme/app_theme.dart';
import 'core/providers/core_providers.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/onboarding/presentation/providers/onboarding_provider.dart';

/// Root widget for LingoTone AI Mobile wired with Riverpod and GoRouter.
class LingoToneApp extends ConsumerStatefulWidget {
  const LingoToneApp({super.key, this.autoRestoreSession = true});

  final bool autoRestoreSession;

  @override
  ConsumerState<LingoToneApp> createState() => _LingoToneAppState();
}

class _LingoToneAppState extends ConsumerState<LingoToneApp> {
  @override
  void initState() {
    super.initState();
    if (widget.autoRestoreSession) {
      Future.microtask(() async {
        if (!mounted) return;
        await ref.read(onboardingControllerProvider.notifier).loadStatus();
        if (!mounted) return;
        await ref.read(authControllerProvider.notifier).restoreSession();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
