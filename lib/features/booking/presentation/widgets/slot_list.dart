import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/time_slot.dart';

/// A scrolling list of free times, with a heading above the first time of
/// each day.
class SlotList extends StatelessWidget {
  const SlotList({
    required this.slots,
    required this.onSlotSelected,
    super.key,
  });

  /// Sorted by start time.
  final List<TimeSlot> slots;

  /// Called with the time the customer tapped. Null locks the list, for
  /// example while a request is running.
  final ValueChanged<TimeSlot>? onSlotSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final onSlotSelected = this.onSlotSelected;
    return ListView.builder(
      padding: const .symmetric(vertical: 8),
      itemCount: slots.length,
      itemBuilder: (context, index) {
        final slot = slots[index];
        final startsNewDay =
            index == 0 || !_isSameDay(slots[index - 1].start, slot.start);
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
              onTap: onSlotSelected == null ? null : () => onSlotSelected(slot),
            ),
          ],
        );
      },
    );
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
