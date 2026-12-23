import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_spacing.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../widgets/auth_validators.dart';

/// Forgot password screen (`ISS-13`).
///
/// Calls `/api/v1/auth/forgot-password` via [dioApiClientProvider] and reports
/// the actual backend status honestly (currently `501` until #27 is completed).
class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  bool _isLoading = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isLoading = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      final response = await ref
          .read(dioApiClientProvider)
          .post(
            ApiEndpoints.authForgotPassword,
            body: {'email': _emailController.text.trim()},
          );

      if (!mounted) return;
      final serverMessage =
          response['message']?.toString().trim().isNotEmpty == true
          ? response['message'].toString()
          : 'Yêu cầu đặt lại mật khẩu đã được ghi nhận.';
      setState(() {
        _isError = false;
        _statusMessage = serverMessage;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      final message = e.statusCode == 501
          ? 'Dịch vụ gửi email đặt lại mật khẩu đang chờ hoàn thiện trên Backend (#27).'
          : e.message;
      setState(() {
        _isError = true;
        _statusMessage = message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _statusMessage = 'Không thể kết nối máy chủ. Vui lòng thử lại sau.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Quên mật khẩu')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Khôi phục mật khẩu',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Nhập email đã đăng ký để gửi yêu cầu đặt lại mật khẩu.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppTextField(
                      label: 'Email',
                      hintText: 'hocvien@example.com',
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      prefixIcon: Icons.email_outlined,
                      enabled: !_isLoading,
                      validator: AuthValidators.validateEmail,
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: _isError
                              ? colorScheme.errorContainer
                              : colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _statusMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _isError
                                ? colorScheme.onErrorContainer
                                : colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    AppButton(
                      label: 'Gửi yêu cầu',
                      isLoading: _isLoading,
                      onPressed: _handleSubmit,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppButton(
                      label: 'Quay lại đăng nhập',
                      variant: AppButtonVariant.text,
                      isDisabled: _isLoading,
                      onPressed: () => context.pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
