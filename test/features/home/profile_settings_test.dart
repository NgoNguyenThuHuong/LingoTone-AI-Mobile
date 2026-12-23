import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/providers/core_providers.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/home/data/gamification_models.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/profile_page.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/settings_page.dart';
import 'package:lingotone_mobile/features/home/presentation/providers/gamification_providers.dart';

class _TrackingAuthController extends AuthController {
  bool logoutCalled = false;

  @override
  AuthState build() => const AuthState(status: AuthStatus.unauthenticated);

  @override
  Future<void> logout() async {
    logoutCalled = true;
  }
}

void main() {
  group('Issue #21 — ProfilePage & SettingsPage', () {
    testWidgets('ProfilePage renders user stats and triggers logout', (
      tester,
    ) async {
      late _TrackingAuthController authController;
      const fixture = ProfileModel(
        id: 'u-1',
        email: 'nhung@lingotone.vn',
        displayName: 'Ngô Cẩm Nhung',
        authProvider: 'local',
        xp: 250,
        level: 3,
        streak: 7,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileProvider.overrideWith((ref) async => fixture),
            authControllerProvider.overrideWith(() {
              authController = _TrackingAuthController();
              return authController;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ProfilePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ngô Cẩm Nhung'), findsOneWidget);
      expect(find.text('nhung@lingotone.vn'), findsOneWidget);
      expect(find.text('250'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('7 ngày'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('profile_logout_button')),
      );
      await tester.tap(find.byKey(const Key('profile_logout_button')));
      await tester.pump();

      expect(authController.logoutCalled, isTrue);
    });

    testWidgets('SettingsPage toggles Dark Mode and Sound switches', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              final themeMode = ref.watch(themeModeProvider);
              return MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: themeMode,
                home: const SettingsPage(),
              );
            },
          ),
        ),
      );

      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(container.read(soundSettingsProvider), isTrue);

      await tester.tap(find.byKey(const Key('settings_dark_mode_switch')));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.dark);

      await tester.tap(find.byKey(const Key('settings_sound_switch')));
      await tester.pumpAndSettle();
      expect(container.read(soundSettingsProvider), isFalse);
      expect(find.text('LingoTone AI Mobile v1.0.0'), findsOneWidget);
    });
  });
}
