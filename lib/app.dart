import 'package:material_ui/material_ui.dart';

import 'config/app_config.dart';
import 'config/routes/app_routes.dart';
import 'config/theme/app_theme.dart';
import 'features/home/presentation/home_placeholder_page.dart';

/// Root widget for LingoTone AI Mobile.
class LingoToneApp extends StatelessWidget {
  const LingoToneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      initialRoute: AppRoutes.home,
      routes: {
        AppRoutes.home: (_) => const HomePlaceholderPage(),
      },
    );
  }
}
