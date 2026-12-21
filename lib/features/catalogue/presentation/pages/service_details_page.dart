import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/service.dart';
import '../cubit/service_details_cubit.dart';

/// Shows one service. Reached from the catalogue or directly through a link.
class ServiceDetailsPage extends StatelessWidget {
  const ServiceDetailsPage({
    required this.serviceId,
    required this.onShowAvailableSlots,
    required this.onBackToCatalogue,
    super.key,
  });

  final String serviceId;

  /// Called when the customer asks for the free times of this service.
  final VoidCallback onShowAvailableSlots;

  /// Called when the customer leaves a dead end (service not found). The
  /// page does not know the router; the caller decides where this leads.
  final VoidCallback onBackToCatalogue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<ServiceDetailsCubit, ServiceDetailsState>(
      builder: (context, state) => Scaffold(
        appBar: AppBar(
          title: Text(switch (state) {
            ServiceDetailsLoaded(:final service) => service.name,
            _ => l10n.serviceTitleFallback,
          }),
        ),
        body: switch (state) {
          ServiceDetailsLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          ServiceDetailsLoaded(:final service, :final savedAt) => _Details(
            service: service,
            savedAt: savedAt,
            onRetry: () => context.read<ServiceDetailsCubit>().load(serviceId),
            onShowAvailableSlots: onShowAvailableSlots,
          ),
          ServiceDetailsNotFound() => _Message(
            text: l10n.serviceNoLongerAvailable,
            actionLabel: l10n.actionBrowseServices,
            onAction: onBackToCatalogue,
          ),
          ServiceDetailsFailure() => _Message(
            text: l10n.serviceLoadFailed,
            actionLabel: l10n.actionRetry,
            onAction: () => context.read<ServiceDetailsCubit>().load(serviceId),
          ),
        },
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({
    required this.service,
    required this.savedAt,
    required this.onRetry,
    required this.onShowAvailableSlots,
  });

  final Service service;

  /// Set when [service] comes from the copy kept on the device.
  final DateTime? savedAt;
  final VoidCallback onRetry;
  final VoidCallback onShowAvailableSlots;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const .all(24),
      children: [
        if (savedAt case final savedAt?)
          _Saved(text: l10n.serviceSaved(savedAt, savedAt), onRetry: onRetry),
        Text(service.name, style: textTheme.headlineSmall),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: .zero,
          leading: const Icon(Icons.schedule),
          title: Text(l10n.serviceDuration(service.duration.inMinutes)),
        ),
        ListTile(
          contentPadding: .zero,
          leading: const Icon(Icons.payments_outlined),
          title: Text(l10n.servicePrice(service.priceCents / 100)),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: onShowAvailableSlots,
          child: Text(l10n.actionSeeAvailableTimes),
        ),
      ],
    );
  }
}

/// Says above the details that they are the copy kept on the device, from when, and offers
/// to ask the backend again. Information, not an error: the
/// service is there.
class _Saved extends StatelessWidget {
  const _Saved({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const .only(bottom: 24),
        padding: const .fromLTRB(12, 12, 12, 4),
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: .circular(8),
        ),
        child: Column(
          crossAxisAlignment: .end,
          children: [
            Row(
              crossAxisAlignment: .start,
              children: [
                Icon(Icons.cloud_off, color: colors.onSecondaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                ),
              ],
            ),
            TextButton(
              onPressed: onRetry,
              child: Text(context.l10n.actionRetry),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });

  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const .all(24),
        child: Column(
          mainAxisSize: .min,
          children: [
            Text(text, textAlign: .center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
