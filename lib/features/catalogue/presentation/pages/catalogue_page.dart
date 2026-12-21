import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/service.dart';
import '../cubit/catalogue_cubit.dart';

/// Lists the services a customer can book and lets them search by name.
class CataloguePage extends StatelessWidget {
  const CataloguePage({
    required this.title,
    required this.onServiceSelected,
    required this.onShowBookings,
    super.key,
  });

  final String title;

  /// Called when the customer picks a service. The page does not know the
  /// router; the caller decides where this leads.
  final ValueChanged<Service> onServiceSelected;

  /// Called when the customer asks for their bookings.
  final VoidCallback onShowBookings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            onPressed: onShowBookings,
            tooltip: l10n.bookingsTitle,
            icon: const Icon(Icons.event),
          ),
        ],
      ),
      body: BlocBuilder<CatalogueCubit, CatalogueState>(
        builder: (context, state) => switch (state) {
          CatalogueLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          // A saved copy is shown even when it is empty, because the note
          // about it sits above the list.
          CatalogueLoaded(:final services, savedAt: null)
              when services.isEmpty =>
            _Message(text: l10n.catalogueEmpty),
          CatalogueLoaded(
            :final services,
            :final query,
            :final matches,
            :final savedAt,
          ) =>
            Column(
              children: [
                if (savedAt != null)
                  _Saved(
                    text: l10n.catalogueSaved(savedAt, savedAt),
                    onRetry: context.read<CatalogueCubit>().load,
                  ),
                // An empty copy gets the note alone: whether there is
                // nothing to book right now is not known.
                if (services.isNotEmpty) ...[
                  _SearchField(
                    onChanged: context.read<CatalogueCubit>().search,
                  ),
                  Expanded(
                    child: matches.isEmpty
                        ? _Message(text: l10n.catalogueNoMatches(query.trim()))
                        : ListView.separated(
                            itemCount: matches.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (_, index) {
                              final service = matches[index];
                              return _ServiceTile(
                                service: service,
                                onTap: () => onServiceSelected(service),
                              );
                            },
                          ),
                  ),
                ],
              ],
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

/// Search box above the list. It owns the text; the cubit only hears about
/// changes, so a rebuild never moves the cursor.
class _SearchField extends StatefulWidget {
  const _SearchField({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const .fromLTRB(16, 12, 16, 8),
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => TextField(
          controller: _controller,
          onChanged: widget.onChanged,
          textInputAction: .search,
          decoration: InputDecoration(
            hintText: l10n.catalogueSearchHint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    onPressed: _clear,
                    tooltip: l10n.actionClearSearch,
                    icon: const Icon(Icons.clear),
                  ),
            border: const OutlineInputBorder(),
          ),
        ),
      ),
    );
  }
}

/// Says above the list that it is the copy kept on the device, from when, and offers
/// to ask the backend again. Information, not an error: the
/// services are there.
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
        margin: const .fromLTRB(16, 12, 16, 0),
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
