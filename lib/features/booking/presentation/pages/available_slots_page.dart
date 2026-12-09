import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/time_slot.dart';
import '../../domain/usecases/get_available_slots.dart';
import '../cubit/available_slots_cubit.dart';

/// Shows the free times of one service, grouped by day.
class AvailableSlotsPage extends StatelessWidget {
  const AvailableSlotsPage({
    required this.serviceId,
    required this.onSlotSelected,
    super.key,
  });

  final String serviceId;

  /// Called with the time the customer tapped.
  final ValueChanged<TimeSlot> onSlotSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.slotsTitle)),
      body: BlocBuilder<AvailableSlotsCubit, AvailableSlotsState>(
        builder: (context, state) => switch (state) {
          AvailableSlotsLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          AvailableSlotsLoaded(:final slots) when slots.isEmpty => _Message(
            text: l10n.slotsEmpty(GetAvailableSlots.windowDays),
          ),
          AvailableSlotsLoaded(:final slots) => _SlotList(
            slots: slots,
            onSlotSelected: onSlotSelected,
          ),
          AvailableSlotsFailure() => _Message(
            text: l10n.slotsLoadFailed,
            actionLabel: l10n.actionRetry,
            onAction: () => context.read<AvailableSlotsCubit>().load(serviceId),
          ),
        },
      ),
    );
  }
}

class _SlotList extends StatelessWidget {
  const _SlotList({required this.slots, required this.onSlotSelected});

  /// Sorted by start time.
  final List<TimeSlot> slots;
  final ValueChanged<TimeSlot> onSlotSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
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
              onTap: () => onSlotSelected(slot),
            ),
          ],
        );
      },
    );
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.actionLabel, this.onAction});

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const .all(24),
        child: Column(
          mainAxisSize: .min,
          children: [
            Text(text, textAlign: .center),
            if (actionLabel case final label?) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(label)),
            ],
          ],
        ),
      ),
    );
  }
}
