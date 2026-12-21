import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/time_slot.dart';
import '../../domain/usecases/get_available_slots.dart';
import '../../domain/usecases/reschedule_booking.dart';
import '../cubit/reschedule_booking_cubit.dart';
import '../widgets/saved_slots_note.dart';
import '../widgets/slot_list.dart';

/// Shows one booking with the free times of its service and moves the
/// booking to the time the customer picks.
class RescheduleBookingPage extends StatelessWidget {
  const RescheduleBookingPage({
    required this.bookingId,
    required this.onDone,
    required this.onBackToBookings,
    super.key,
  });

  final String bookingId;

  /// Called when the customer leaves the screen after the booking was
  /// moved.
  final VoidCallback onDone;

  /// Called when there is nothing to move and the customer wants to see
  /// their bookings.
  final VoidCallback onBackToBookings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.rescheduleTitle)),
      body: BlocBuilder<RescheduleBookingCubit, RescheduleBookingState>(
        builder: (context, state) => switch (state) {
          RescheduleBookingLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          RescheduleBookingLoadFailure() => _Message(
            text: l10n.rescheduleLoadFailed,
            actionLabel: l10n.actionRetry,
            onAction: () =>
                context.read<RescheduleBookingCubit>().load(bookingId),
          ),
          RescheduleBookingNotFound() => _Message(
            text: l10n.rescheduleNotPossible,
            actionLabel: l10n.bookingsTitle,
            onAction: onBackToBookings,
          ),
          RescheduleBookingReady() => _Picker(
            state: state,
            onRetry: () =>
                context.read<RescheduleBookingCubit>().load(bookingId),
          ),
          RescheduleBookingDone(:final booking) => _Message(
            icon: Icons.check_circle_outline,
            text: l10n.rescheduleDone,
            detail: l10n.bookingWhen(booking.start, booking.start),
            actionLabel: l10n.actionDone,
            onAction: onDone,
          ),
        },
      ),
    );
  }
}

/// The booking as it is now, above the times it can be moved to.
class _Picker extends StatelessWidget {
  const _Picker({required this.state, required this.onRetry});

  final RescheduleBookingReady state;

  /// Loads the booking and the free times again.
  final VoidCallback onRetry;

  Future<void> _askAndMove(BuildContext context, TimeSlot slot) async {
    // Read before the dialog opens: the list may be gone when it closes.
    final cubit = context.read<RescheduleBookingCubit>();
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.rescheduleQuestion),
        content: Text(l10n.bookingWhen(slot.start, slot.start)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionKeepTime),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.actionMoveBooking),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await cubit.reschedule(slot);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final booking = state.upcoming.booking;
    final isMoving = state.movingTo != null;
    final problem = switch (state.problem) {
      null => null,
      .slotUnavailable => l10n.rescheduleSlotUnavailable,
      .tooLate => l10n.rescheduleTooLate(RescheduleBooking.notice.inHours),
      .failed => l10n.rescheduleFailed,
    };
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        // Keeps its height, so the list does not jump when a move starts.
        SizedBox(
          height: 4,
          child: isMoving ? const LinearProgressIndicator() : null,
        ),
        Padding(
          padding: const .fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Text(
                state.upcoming.serviceName ?? l10n.bookingServiceUnknown,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.rescheduleCurrentTime(
                  l10n.bookingWhen(booking.start, booking.start),
                ),
              ),
            ],
          ),
        ),
        if (problem != null) _Problem(text: problem),
        const Divider(height: 1),
        if (state.slotsSavedAt case final savedAt?)
          SavedSlotsNote(
            savedAt: savedAt,
            // Not while a move runs: loading would drop its result.
            onRetry: isMoving ? null : onRetry,
          ),
        Expanded(
          child: state.slots.isEmpty
              ? _Message(text: l10n.slotsEmpty(GetAvailableSlots.windowDays))
              : SlotList(
                  slots: state.slots,
                  // One move at a time.
                  onSlotSelected: isMoving
                      ? null
                      : (slot) => _askAndMove(context, slot),
                ),
        ),
      ],
    );
  }
}

/// Says above the list why the last attempt did not go through.
class _Problem extends StatelessWidget {
  const _Problem({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const .fromLTRB(16, 0, 16, 12),
        padding: const .all(12),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: .circular(8),
        ),
        child: Text(text, style: TextStyle(color: colors.onErrorContainer)),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    this.icon,
    this.detail,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final IconData? icon;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const .all(24),
        child: Column(
          mainAxisSize: .min,
          children: [
            if (icon case final icon?) ...[
              Icon(icon, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
            ],
            Text(text, textAlign: .center),
            if (detail case final detail?) ...[
              const SizedBox(height: 8),
              Text(
                detail,
                textAlign: .center,
                style: theme.textTheme.titleMedium,
              ),
            ],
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
