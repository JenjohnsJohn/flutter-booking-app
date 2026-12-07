import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/service.dart';
import '../cubit/catalogue_cubit.dart';

/// Lists the services a customer can book.
class CataloguePage extends StatelessWidget {
  const CataloguePage({
    required this.title,
    required this.onServiceSelected,
    super.key,
  });

  final String title;

  /// Called when the customer picks a service. The page does not know the
  /// router; the caller decides where this leads.
  final ValueChanged<Service> onServiceSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: BlocBuilder<CatalogueCubit, CatalogueState>(
        builder: (context, state) => switch (state) {
          CatalogueLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          CatalogueLoaded(:final services) when services.isEmpty => _Message(
            text: l10n.catalogueEmpty,
          ),
          CatalogueLoaded(:final services) => ListView.separated(
            itemCount: services.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, index) {
              final service = services[index];
              return _ServiceTile(
                service: service,
                onTap: () => onServiceSelected(service),
              );
            },
          ),
          CatalogueFailure() => _Message(
            text: l10n.catalogueLoadFailed,
            onRetry: context.read<CatalogueCubit>().load,
          ),
        },
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service, required this.onTap});

  final Service service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      onTap: onTap,
      title: Text(service.name),
      subtitle: Text(l10n.serviceDuration(service.duration.inMinutes)),
      trailing: Text(
        l10n.servicePrice(service.priceCents / 100),
        style: Theme.of(context).textTheme.titleMedium,
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const .all(24),
        child: Column(
          mainAxisSize: .min,
          children: [
            Text(text, textAlign: .center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onRetry,
                child: Text(context.l10n.actionRetry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
