import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/page_message.dart';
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
          AvailableSlotsLoaded(
            :final slots,
            :final savedAt,
            :final backendBusy,
          ) =>
            SlotList(
              slots: slots,
              onSlotSelected: onSlotSelected,
              // Also with no times: one may have become free.
              onRefresh: () =>
                  context.read<AvailableSlotsCubit>().refresh(serviceId),
              // Part of the list, so it scrolls away with the times.
              header: savedAt == null
                  ? null
                  : SavedSlotsNote(
                      savedAt: savedAt,
                      backendBusy: backendBusy,
                      onRetry: () =>
                          context.read<AvailableSlotsCubit>().load(serviceId),
                    ),
              empty: PageMessage(
                text: l10n.slotsEmpty(GetAvailableSlots.windowDays),
                scrolls: false,
              ),
            ),
          AvailableSlotsFailure() => PageMessage(
            text: l10n.slotsLoadFailed,
            actionLabel: l10n.actionRetry,
            onAction: () => context.read<AvailableSlotsCubit>().load(serviceId),
          ),
        },
      ),
    );
  }
}
