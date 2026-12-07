import 'package:material_ui/material_ui.dart';

import '../features/home/presentation/home_page.dart';
import 'config/app_config.dart';
import 'theme/app_theme.dart';

/// Root widget. Takes its [AppConfig] as a parameter so tests can pump the
/// app with any flavour without touching compile-time defines.
class BookingApp extends StatelessWidget {
  const BookingApp({required this.config, super.key});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: config.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => _FlavorBanner(config: config, child: child!),
      home: HomePage(config: config),
    );
  }
}

/// Marks non-production builds so a tester can always tell which backend
/// the app on their phone is talking to.
class _FlavorBanner extends StatelessWidget {
  const _FlavorBanner({required this.config, required this.child});

  final AppConfig config;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (config.isProduction) return child;
    return Banner(
      message: config.flavor.name.toUpperCase(),
      location: .topEnd,
      child: child,
    );
  }
}
