import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/offline_note.dart';
import '../../../../app/widgets/page_message.dart';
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
            PageMessage(
              text: l10n.catalogueEmpty,
              // A service may have been added since.
              onRefresh: context.read<CatalogueCubit>().refresh,
            ),
          CatalogueLoaded(
            :final services,
            :final query,
            :final matches,
            :final savedAt,
          ) =>
            Column(
              children: [
                // The search field stays in place. An empty copy has none:
                // whether there is nothing to book right now is not known,
                // so it gets the note alone.
                if (services.isNotEmpty)
                  _SearchField(
                    onChanged: context.read<CatalogueCubit>().search,
                  ),
                Expanded(
                  // Pulling the list down loads the catalogue again. With
                  // a search that matches nothing the message is pulled:
                  // it is part of the same scroll view.
                  child: RefreshIndicator(
                    onRefresh: context.read<CatalogueCubit>().refresh,
                    child: CustomScrollView(
                      slivers: [
                        // Part of the list, so it scrolls away with the
                        // services: with large text on a small screen a note
                        // that stayed in place would leave them no room.
                        if (savedAt != null)
                          SliverToBoxAdapter(
                            child: OfflineNote.withRetry(
                              text: l10n.catalogueSaved(savedAt, savedAt),
                              margin: const .fromLTRB(16, 4, 16, 8),
                              onRetry: context.read<CatalogueCubit>().load,
                            ),
                          ),
                        if (services.isNotEmpty && matches.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: PageMessage(
                              text: l10n.catalogueNoMatches(query.trim()),
                              scrolls: false,
                            ),
                          )
                        else
                          SliverList.separated(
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
                      ],
                    ),
                  ),
                ),
              ],
            ),
          CatalogueFailure() => PageMessage(
            text: l10n.catalogueLoadFailed,
            actionLabel: l10n.actionRetry,
            onAction: context.read<CatalogueCubit>().load,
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

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service, required this.onTap});

  final Service service;
  final VoidCallback onTap;

  /// The share of the row the price may take when it stands beside the
  /// name. A wider price goes under the duration.
  static const _priceShare = 0.4;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final priceText = l10n.servicePrice(service.priceCents / 100);
    final priceStyle = Theme.of(context).textTheme.titleMedium;
    final price = Text(priceText, style: priceStyle);
    final duration = Text(l10n.serviceDuration(service.duration.inMinutes));

    return LayoutBuilder(
      builder: (context, constraints) {
        // In a large font the price would leave the name a few letters a
        // line, and in a very large one no room at all - which a ListTile
        // refuses to lay out.
        final painter = TextPainter(
          text: TextSpan(text: priceText, style: priceStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final beside = painter.width <= constraints.maxWidth * _priceShare;
        painter.dispose();

        return ListTile(
          onTap: onTap,
          title: Text(service.name),
          subtitle: beside
              ? duration
              : Column(crossAxisAlignment: .start, children: [duration, price]),
          trailing: beside ? price : null,
        );
      },
    );
  }
}
