import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/providers/core_providers.dart';
import '../../data/auth_models.dart';

enum AuthStatus {
  initializing,
  unauthenticated,
  authenticated,
  loading,
  sessionExpired,
  recoverableNetworkError,
  storageError,
}

class AuthState {
  const AuthState({required this.status, this.user, this.errorMessage});

  const AuthState.initializing()
    : status = AuthStatus.initializing,
      user = null,
      errorMessage = null;

  final AuthStatus status;
  final AuthUserModel? user;
  final String? errorMessage;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && user != null;

  bool get isInitializing => status == AuthStatus.initializing;

  bool get isLoading => status == AuthStatus.loading;

  AuthState copyWith({
    AuthStatus? status,
    AuthUserModel? user,
    String? errorMessage,
    bool clearUser = false,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthController extends Notifier<AuthState> {
  int _sessionEpoch = 0;

  @override
  AuthState build() => const AuthState.initializing();

  /// Restores and verifies persisted session without logging out on transient network errors.
  Future<void> restoreSession() async {
    final epochAtStart = _sessionEpoch;
    final storage = ref.read(tokenStorageProvider);

    try {
      final session = await storage.readSession();
      if (epochAtStart != _sessionEpoch) return;

      if (session == null || !session.isValid) {
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }

      final me = await ref.read(authRemoteDataSourceProvider).getCurrentUser();
      if (epochAtStart != _sessionEpoch) return;

      final userId = me['userId']?.toString() ?? session.userId ?? '';
      final email = me['email']?.toString() ?? session.email ?? '';
      if (userId.isEmpty || email.isEmpty) {
        await storage.clearSession();
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }

      state = AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserModel(
          id: userId,
          email: email,
          displayName: email.split('@').first,
          authProvider: 'restored',
          xp: 0,
          level: 1,
          streak: 0,
        ),
      );
    } on AppException catch (e) {
      if (epochAtStart != _sessionEpoch) return;
      if (e.type == AppErrorType.storageFailure) {
        state = AuthState(
          status: AuthStatus.storageError,
          errorMessage: e.message,
        );
        return;
      }
      if (e.type == AppErrorType.network || e.type == AppErrorType.timeout) {
        // Keep stored session intact; allow user to retry without forcing logout.
        state = AuthState(
          status: AuthStatus.recoverableNetworkError,
          errorMessage: e.message,
        );
        return;
      }
      if (e.type == AppErrorType.sessionExpired ||
          e.type == AppErrorType.unauthorized) {
        state = AuthState(
          status: AuthStatus.sessionExpired,
          errorMessage: e.message,
        );
        return;
      }
      state = AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: e.message,
      );
    } catch (_) {
      if (epochAtStart != _sessionEpoch) return;
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: 'Không thể khôi phục phiên đăng nhập.',
      );
    }
  }

  Future<bool> login({required String email, required String password}) async {
    return _authenticate(() {
      return ref
          .read(authRemoteDataSourceProvider)
          .login(email: email, password: password);
    });
  }

  Future<bool> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    return _authenticate(() {
      return ref
          .read(authRemoteDataSourceProvider)
          .register(email: email, password: password, displayName: displayName);
    });
  }

  Future<bool> loginWithGoogle({required String idToken}) async {
    return _authenticate(() {
      return ref
          .read(authRemoteDataSourceProvider)
          .loginWithGoogle(idToken: idToken);
    });
  }

  Future<void> logout() async {
    _sessionEpoch++;
    try {
      await ref.read(authRemoteDataSourceProvider).logout();
    } catch (_) {
      // Ensure local state is cleared even if network logout call fails.
    }
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  void handleSessionExpired() {
    _sessionEpoch++;
    state = const AuthState(
      status: AuthStatus.sessionExpired,
      errorMessage: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
    );
  }

  Future<bool> _authenticate(
    Future<AuthSessionResult> Function() action,
  ) async {
    final epochAtStart = _sessionEpoch;
    state = state.copyWith(status: AuthStatus.loading, clearError: true);

    try {
      final result = await action();
      if (epochAtStart != _sessionEpoch) return false;

      state = AuthState(status: AuthStatus.authenticated, user: result.user);
      return true;
    } on AppException catch (e) {
      if (epochAtStart != _sessionEpoch) return false;
      final nextStatus = switch (e.type) {
        AppErrorType.storageFailure => AuthStatus.storageError,
        AppErrorType.network ||
        AppErrorType.timeout => AuthStatus.recoverableNetworkError,
        _ => AuthStatus.unauthenticated,
      };
      state = AuthState(status: nextStatus, errorMessage: e.message);
      return false;
    } catch (_) {
      if (epochAtStart != _sessionEpoch) return false;
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: 'Đăng nhập thất bại. Vui lòng thử lại.',
      );
      return false;
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
