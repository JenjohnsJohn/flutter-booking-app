import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../core/di/service_locator.dart';
import '../features/catalogue/presentation/cubit/catalogue_cubit.dart';
import '../features/catalogue/presentation/pages/catalogue_page.dart';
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
      home: BlocProvider(
        create: (_) => sl<CatalogueCubit>()..load(),
        child: CataloguePage(title: config.appName),
      ),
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
