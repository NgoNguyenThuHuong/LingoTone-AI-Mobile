import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../config/app_config.dart';
import '../../core/errors/app_exception.dart';
import '../../core/providers/core_providers.dart';
import '../auth/presentation/providers/auth_provider.dart';

/// Minimal debug-only screen sharing the single [AuthController] and [TokenStorage] providers.
class GoogleOAuthDebugPage extends ConsumerStatefulWidget {
  const GoogleOAuthDebugPage({super.key});

  @override
  ConsumerState<GoogleOAuthDebugPage> createState() =>
      _GoogleOAuthDebugPageState();
}

class _GoogleOAuthDebugPageState extends ConsumerState<GoogleOAuthDebugPage> {
  static const String _webClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '824040835000-3j48pcc70sn9toqo2js1fs31ctsm1nft.apps.googleusercontent.com',
  );

  bool _initialized = false;
  bool _loading = false;
  String _status =
      'Ready. Tap an action below to verify auth or SecureStorage.';

  @override
  void initState() {
    super.initState();
    _checkStoredSession();
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _webClientId);
    _initialized = true;
  }

  Future<void> _checkStoredSession() async {
    try {
      final session = await ref.read(tokenStorageProvider).readSession();
      if (!mounted) return;
      if (session == null) {
        setState(() => _status = 'No stored session in SecureTokenStorage.');
        return;
      }
      setState(() {
        _status =
            'Stored session found in Android Keystore\n'
            'User ID: ${session.userId}\n'
            'Email: ${session.email}\n'
            'AccessToken: present (${session.accessToken.length} chars)\n'
            'RefreshToken: present (${session.refreshToken.length} chars)';
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Storage Error: ${e.message}');
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (!kDebugMode || _loading) return;
    setState(() {
      _loading = true;
      _status = 'Opening Google account picker...';
    });

    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        setState(
          () => _status = 'Error: Google Sign-In returned empty idToken.',
        );
        return;
      }

      final ok = await ref
          .read(authControllerProvider.notifier)
          .loginWithGoogle(idToken: idToken);
      final authState = ref.read(authControllerProvider);
      if (ok && authState.user != null) {
        setState(() {
          _status =
              'SUCCESS (HTTP 200 via AuthController)\n'
              'User ID: ${authState.user!.id}\n'
              'Email: ${authState.user!.email}\n'
              'Provider: ${authState.user!.authProvider}';
        });
      } else {
        setState(
          () => _status = 'Google Sign-In failed: ${authState.errorMessage}',
        );
      }
    } on GoogleSignInException catch (e) {
      setState(
        () => _status =
            'GoogleSignInException: ${e.code.name} (${e.description})',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleRegisterTestAccount() async {
    if (!kDebugMode || _loading) return;
    setState(() {
      _loading = true;
      _status = 'Registering test user against ${AppConfig.apiBaseUrl}...';
    });
    try {
      final ts = DateTime.now().microsecondsSinceEpoch;
      final ok = await ref
          .read(authControllerProvider.notifier)
          .register(
            email: 'android_ss_$ts@lingotone.test',
            password: 'Password123!',
            displayName: 'Android SecureStorage Tester',
          );
      final authState = ref.read(authControllerProvider);
      setState(() {
        _status = ok
            ? 'TEST_REGISTER_SAVED\nUser ID: ${authState.user?.id}'
            : 'Register Error: ${authState.errorMessage}';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleVerifyProtectedMe() async {
    if (!kDebugMode || _loading) return;
    setState(() => _loading = true);
    try {
      final me = await ref.read(authRemoteDataSourceProvider).getCurrentUser();
      setState(() {
        _status = 'PROTECTED_ME_OK (HTTP 200)\nUser ID: ${me['userId']}';
      });
    } on AppException catch (e) {
      setState(
        () => _status = 'Protected /me Error (${e.statusCode}): ${e.message}',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleSignOut() async {
    if (!kDebugMode || _loading) return;
    setState(() => _loading = true);
    try {
      await ref.read(authControllerProvider.notifier).logout();
      await _ensureInitialized();
      await GoogleSignIn.instance.signOut();
      setState(() {
        _status = 'LOGOUT_OK: Backend revoked & SecureTokenStorage cleared.';
      });
    } catch (e) {
      setState(() => _status = 'Logout Error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Debug: Auth & SecureStorage')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Backend: ${AppConfig.apiBaseUrl} | State: ${authState.status.name}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loading ? null : _handleGoogleSignIn,
              icon: const Icon(Icons.login),
              label: const Text('Sign in with Google'),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _loading ? null : _handleRegisterTestAccount,
              child: const Text('Register Test User & Save Session'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _loading ? null : _handleVerifyProtectedMe,
              child: const Text('Verify Protected /me'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _loading ? null : _checkStoredSession,
              child: const Text('Read SecureTokenStorage'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _loading ? null : _handleSignOut,
              child: const Text('Logout & Clear Session'),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade400),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(_status),
            ),
          ],
        ),
      ),
    );
  }
}
