import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/di/service_locator.dart';
import '../../features/booking/presentation/cubit/available_slots_cubit.dart';
import '../../features/booking/presentation/pages/available_slots_page.dart';
import '../../features/catalogue/presentation/cubit/catalogue_cubit.dart';
import '../../features/catalogue/presentation/cubit/service_details_cubit.dart';
import '../../features/catalogue/presentation/pages/catalogue_page.dart';
import '../../features/catalogue/presentation/pages/service_details_page.dart';
import '../../l10n/l10n.dart';
import '../config/app_config.dart';
import 'app_routes.dart';

/// Builds the app's router.
///
/// This is the only place that knows both go_router and the feature pages.
/// Pages report what the customer did through callbacks and never import the
/// router, so they stay testable with a plain `MaterialApp`.
///
/// A new router is created per app instance (and per test) because it holds
/// navigation state.
GoRouter createAppRouter(
  AppConfig config, {
  String initialLocation = AppRoutes.catalogue,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.catalogue,
        builder: (context, state) => BlocProvider(
          create: (_) => sl<CatalogueCubit>()..load(),
          child: CataloguePage(
            title: config.appName,
            onServiceSelected: (service) =>
                context.push(AppRoutes.serviceDetails(service.id)),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.serviceDetailsPattern,
        builder: (context, state) {
          final serviceId = state.pathParameters[AppRoutes.serviceIdParam]!;
          return BlocProvider(
            create: (_) => sl<ServiceDetailsCubit>()..load(serviceId),
            child: ServiceDetailsPage(
              serviceId: serviceId,
              onShowAvailableSlots: () =>
                  context.push(AppRoutes.availableSlots(serviceId)),
              onBackToCatalogue: () => context.go(AppRoutes.catalogue),
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.availableSlotsPattern,
        builder: (context, state) {
          final serviceId = state.pathParameters[AppRoutes.serviceIdParam]!;
          return BlocProvider(
            create: (_) => sl<AvailableSlotsCubit>()..load(serviceId),
            child: AvailableSlotsPage(serviceId: serviceId),
          );
        },
      ),
    ],
    errorBuilder: (context, state) => _UnknownLocationPage(
      onBackToCatalogue: () => context.go(AppRoutes.catalogue),
    ),
  );
}

/// Shown for a location no route matches, for example an outdated link.
class _UnknownLocationPage extends StatelessWidget {
  const _UnknownLocationPage({required this.onBackToCatalogue});

  final VoidCallback onBackToCatalogue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.pageNotFoundTitle)),
      body: Center(
        child: Padding(
          padding: const .all(24),
          child: Column(
            mainAxisSize: .min,
            children: [
              Text(l10n.pageNotFoundMessage, textAlign: .center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onBackToCatalogue,
                child: Text(l10n.actionBrowseServices),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
