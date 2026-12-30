import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/time_slot.dart';

/// A scrolling list of free times, with a heading above the first time of
/// each day.
///
/// What a page says above the times goes into [header] and scrolls away
/// with them. A header that stayed in place would leave no room for the
/// times on a small screen with large text.
class SlotList extends StatelessWidget {
  const SlotList({
    required this.slots,
    required this.onSlotSelected,
    this.header,
    this.empty,
    this.controller,
    this.onRefresh,
    this.canRefresh = true,
    super.key,
  });

  /// Sorted by start time.
  final List<TimeSlot> slots;

  /// Called with the time the customer tapped. Null locks the list, for
  /// example while a request is running.
  final ValueChanged<TimeSlot>? onSlotSelected;

  /// Shown above the first day, as part of what scrolls.
  final Widget? header;

  /// Shown below [header] when there are no [slots], in the middle of the
  /// space that is left.
  final Widget? empty;

  /// For a page that has to bring the top of the list back into view.
  final ScrollController? controller;

  /// With it the list can be pulled down, and the indicator turns until
  /// the future completes. The list then moves under a finger also when
  /// its times do not fill the page, or there are none: what does not
  /// scroll cannot be pulled.
  final RefreshCallback? onRefresh;

  /// False while a pull would load nothing: it then shows no indicator
  /// and calls nothing. Leaving [onRefresh] out for that time would build
  /// another list, and the customer would be back at its top. Without
  /// [onRefresh] it has no meaning.
  final bool canRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final onSlotSelected = this.onSlotSelected;
    final onRefresh = this.onRefresh;
    final list = CustomScrollView(
      controller: controller,
      // Said here because a list with a [controller] of its own is not
      // always scrollable by default.
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (header case final header?) SliverToBoxAdapter(child: header),
        if (slots.isEmpty)
          SliverFillRemaining(hasScrollBody: false, child: empty)
        else
          SliverPadding(
            padding: const .symmetric(vertical: 8),
            sliver: SliverList.builder(
              itemCount: slots.length,
              itemBuilder: (context, index) {
                final slot = slots[index];
                final startsNewDay =
                    index == 0 ||
                    !_isSameDay(slots[index - 1].start, slot.start);
                return Column(
                  crossAxisAlignment: .start,
                  children: [
                    if (startsNewDay)
                      Padding(
                        padding: const .fromLTRB(16, 16, 16, 4),
                        child: Semantics(
                          header: true,
                          child: Text(
                            l10n.slotDay(slot.start),
                            style: textTheme.titleMedium,
                          ),
                        ),
                      ),
                    ListTile(
                      leading: const Icon(Icons.schedule),
                      title: Text(l10n.slotTime(slot.start)),
                      trailing: const Icon(Icons.chevron_right),
                      enabled: onSlotSelected != null,
                      onTap: onSlotSelected == null
                          ? null
                          : () => onSlotSelected(slot),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
    return onRefresh == null
        ? list
        : RefreshIndicator(
            onRefresh: onRefresh,
            notificationPredicate: (notification) =>
                canRefresh && defaultScrollNotificationPredicate(notification),
            child: list,
          );
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
