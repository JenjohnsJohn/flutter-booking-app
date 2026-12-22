import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'config/app_config.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';
import 'theme/app_theme.dart';

/// Root widget. Takes its [AppConfig] as a parameter so tests can pump the
/// app with any flavour without touching compile-time defines.
class BookingApp extends StatefulWidget {
  const BookingApp({
    required this.config,
    this.initialLocation = AppRoutes.catalogue,
    this.onResumed,
    super.key,
  });

  final AppConfig config;

  /// Where the app starts. Tests use it to open a screen the way a deep
  /// link would.
  final String initialLocation;

  /// Called every time the app comes back to the foreground. `main` uses it
  /// to send what waited for a connection: coming back to the app is the
  /// moment the customer is most likely online again and looking.
  final VoidCallback? onResumed;

  @override
  State<BookingApp> createState() => _BookingAppState();
}

class _BookingAppState extends State<BookingApp> {
  // Created once: the router holds the navigation stack and must survive
  // rebuilds of the root widget.
  late final GoRouter _router = createAppRouter(
    widget.config,
    initialLocation: widget.initialLocation,
  );

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Read from the widget at the time of the call, so a rebuilt root
      // widget is asked for its own callback.
      onResume: () => widget.onResumed?.call(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    return MaterialApp.router(
      title: config.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: _router,
      builder: (context, child) => _FlavorBanner(config: config, child: child!),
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
