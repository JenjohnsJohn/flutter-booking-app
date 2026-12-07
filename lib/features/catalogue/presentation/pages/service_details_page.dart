import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/service.dart';
import '../cubit/service_details_cubit.dart';

/// Shows one service. Reached from the catalogue or directly through a link.
class ServiceDetailsPage extends StatelessWidget {
  const ServiceDetailsPage({
    required this.serviceId,
    required this.onBackToCatalogue,
    super.key,
  });

  final String serviceId;

  /// Called when the customer leaves a dead end (service not found). The
  /// page does not know the router; the caller decides where this leads.
  final VoidCallback onBackToCatalogue;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ServiceDetailsCubit, ServiceDetailsState>(
      builder: (context, state) => Scaffold(
        appBar: AppBar(
          title: Text(switch (state) {
            ServiceDetailsLoaded(:final service) => service.name,
            _ => 'Service',
          }),
        ),
        body: switch (state) {
          ServiceDetailsLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          ServiceDetailsLoaded(:final service) => _Details(service: service),
          ServiceDetailsNotFound() => _Message(
            text: 'This service is no longer available.',
            actionLabel: 'Browse services',
            onAction: onBackToCatalogue,
          ),
          ServiceDetailsFailure() => _Message(
            text: 'The service could not be loaded.',
            actionLabel: 'Try again',
            onAction: () => context.read<ServiceDetailsCubit>().load(serviceId),
          ),
        },
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.service});

  final Service service;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final price = (service.priceCents / 100).toStringAsFixed(2);
    return ListView(
      padding: const .all(24),
      children: [
        Text(service.name, style: textTheme.headlineSmall),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: .zero,
          leading: const Icon(Icons.schedule),
          title: Text('${service.duration.inMinutes} min'),
        ),
        ListTile(
          contentPadding: .zero,
          leading: const Icon(Icons.payments_outlined),
          title: Text('€$price'),
        ),
      ],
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
