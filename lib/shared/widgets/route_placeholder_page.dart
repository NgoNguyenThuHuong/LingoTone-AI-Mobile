import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/routes/app_routes.dart';
import '../../config/theme/app_spacing.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import 'shared_widgets.dart';

/// Minimal placeholder screen for routes pending feature implementation in later Issues.
class RoutePlaceholderPage extends ConsumerWidget {
  const RoutePlaceholderPage({
    super.key,
    required this.title,
    required this.issueRef,
    this.subtitle,
  });

  final String title;
  final String issueRef;
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);

    return AppScaffold(
      title: title,
      actions: [
        if (authState.isAuthenticated)
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
      ],
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Màn hình khung chờ triển khai ($issueRef)',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(subtitle!),
                    ],
                    if (authState.isAuthenticated) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Đã đăng nhập: ${authState.user?.email ?? ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (kDebugMode && !authState.isAuthenticated) ...[
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  label: 'Debug: Auth & SecureStorage',
                  icon: Icons.bug_report_outlined,
                  variant: AppButtonVariant.outlined,
                  onPressed: () => context.push(AppRoutes.debugAuth),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Startup splash view that displays loading or recoverable network retry.
class AppSplashView extends ConsumerWidget {
  const AppSplashView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);

    return AppScaffold(
      body: switch (authState.status) {
        AuthStatus.recoverableNetworkError => AppErrorState(
          title: 'Không thể kết nối máy chủ',
          message:
              authState.errorMessage ??
              'Vui lòng kiểm tra kết nối mạng và thử lại.',
          onRetry: () =>
              ref.read(authControllerProvider.notifier).restoreSession(),
        ),
        AuthStatus.storageError => AppErrorState(
          title: 'Lỗi bộ nhớ bảo mật',
          message:
              authState.errorMessage ??
              'Không thể đọc phiên đăng nhập an toàn.',
          onRetry: () =>
              ref.read(authControllerProvider.notifier).restoreSession(),
        ),
        _ => const AppLoading(message: 'Đang khởi tạo LingoTone AI...'),
      },
    );
  }
}
