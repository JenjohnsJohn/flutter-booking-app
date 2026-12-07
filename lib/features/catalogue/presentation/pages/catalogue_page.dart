import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/service.dart';
import '../cubit/catalogue_cubit.dart';

/// Lists the services a customer can book.
class CataloguePage extends StatelessWidget {
  const CataloguePage({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: BlocBuilder<CatalogueCubit, CatalogueState>(
        builder: (context, state) => switch (state) {
          CatalogueLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          CatalogueLoaded(:final services) when services.isEmpty =>
            const _Message(text: 'No services are available right now.'),
          CatalogueLoaded(:final services) => ListView.separated(
            itemCount: services.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, index) => _ServiceTile(service: services[index]),
          ),
          CatalogueFailure() => _Message(
            text: 'The services could not be loaded.',
            onRetry: context.read<CatalogueCubit>().load,
          ),
        },
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service});

  final Service service;

  @override
  Widget build(BuildContext context) {
    final price = (service.priceCents / 100).toStringAsFixed(2);
    return ListTile(
      title: Text(service.name),
      subtitle: Text('${service.duration.inMinutes} min'),
      trailing: Text('€$price', style: Theme.of(context).textTheme.titleMedium),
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
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ],
        ),
      ),
    );
  }
}
