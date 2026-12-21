import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/time_slot.dart';
import '../../domain/usecases/get_available_slots.dart';
import '../cubit/available_slots_cubit.dart';
import '../widgets/saved_slots_note.dart';
import '../widgets/slot_list.dart';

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
          AvailableSlotsLoaded(:final slots, :final savedAt) => Column(
            crossAxisAlignment: .stretch,
            children: [
              if (savedAt != null)
                SavedSlotsNote(
                  savedAt: savedAt,
                  onRetry: () =>
                      context.read<AvailableSlotsCubit>().load(serviceId),
                ),
              Expanded(
                child: slots.isEmpty
                    ? _Message(
                        text: l10n.slotsEmpty(GetAvailableSlots.windowDays),
                      )
                    : SlotList(slots: slots, onSlotSelected: onSlotSelected),
              ),
            ],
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
