import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/confirm_dialog.dart';
import '../../../../app/widgets/offline_note.dart';
import '../../../../app/widgets/page_message.dart';
import '../../../../app/widgets/problem_note.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/entities/upcoming_booking.dart';
import '../../domain/usecases/cancel_booking.dart';
import '../cubit/my_bookings_cubit.dart';

/// Notes stand between list entries here, so they keep a gap on both sides.
const EdgeInsets _noteMargin = .fromLTRB(16, 8, 16, 8);

/// Lists the customer's upcoming bookings and lets them cancel or move one.
class MyBookingsPage extends StatelessWidget {
  const MyBookingsPage({
    required this.onBrowseServices,
    required this.onReschedule,
    super.key,
  });

  /// Called when a customer without bookings wants to see what can be
  /// booked.
  final VoidCallback onBrowseServices;

  /// Called with the id of the booking the customer wants to move to
  /// another time. Only the id: the list may hold a time the booking no
  /// longer has, and the screen that moves it loads the booking itself.
  final ValueChanged<String> onReschedule;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.bookingsTitle)),
      body: BlocBuilder<MyBookingsCubit, MyBookingsState>(
        builder: (context, state) => switch (state) {
          MyBookingsLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          // With unsent cancellations or a saved copy the list is shown even
          // when it is empty, because the note about them sits above it.
          MyBookingsLoaded(
            :final bookings,
            unsentCancellations: 0,
            savedAt: null,
          )
              when bookings.isEmpty =>
            PageMessage(
              text: l10n.bookingsEmpty,
              actionLabel: l10n.actionBrowseServices,
              onAction: onBrowseServices,
              // A booking made elsewhere shows up without leaving the
              // page. Nothing runs that a pull could spoil: this state has
              // no booking to cancel and no cancellation waiting.
              onRefresh: context.read<MyBookingsCubit>().refresh,
            ),
          MyBookingsLoaded() => _BookingList(
            state: state,
            onReschedule: onReschedule,
          ),
          MyBookingsFailure() => PageMessage(
            text: l10n.bookingsLoadFailed,
            actionLabel: l10n.actionRetry,
            onAction: () =>
                context.read<MyBookingsCubit>().load(retryNow: true),
          ),
        },
      ),
    );
  }
}

class _BookingList extends StatelessWidget {
  const _BookingList({required this.state, required this.onReschedule});

  final MyBookingsLoaded state;
  final ValueChanged<String> onReschedule;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final problem = switch (state.cancelProblem) {
      null => null,
      .tooLate => l10n.cancelBookingTooLate(CancelBooking.notice.inHours),
      .failed => l10n.cancelBookingFailed,
    };
    // A busy server is not the customer's connection: the note must not
    // send them looking for a signal.
    final unsentText = state.unsentBackendBusy
        ? l10n.cancellationsUnsentBusy(state.unsentCancellations)
        : l10n.cancellationsUnsent(state.unsentCancellations);
    return RefreshIndicator(
      onRefresh: context.read<MyBookingsCubit>().refresh,
      // Not while a cancellation runs: the cubit would not load then, and
      // an indicator that goes away at once looks like "nothing new".
      notificationPredicate: (notification) =>
          !state.isBusy && defaultScrollNotificationPredicate(notification),
      child: ListView(
        // No physics of its own: as the page's primary scroll view the
        // list can be pulled also when one booking does not fill the
        // screen.
        padding: const .symmetric(vertical: 8),
        children: [
          if (problem != null) ProblemNote(text: problem),
          // Above the bookings it is about: they look like any other one.
          if (state.notCancelled.isNotEmpty)
            ProblemNote(
              text: l10n.cancellationsGivenUp(state.notCancelled.length),
            ),
          if (state.savedAt case final savedAt?)
            OfflineNote.withRetry(
              text: state.backendBusy
                  ? l10n.bookingsSavedBusy(savedAt, savedAt)
                  : l10n.bookingsSaved(savedAt, savedAt),
              margin: _noteMargin,
              // Not while a cancellation runs: loading would drop its result.
              onRetry: state.isBusy
                  ? null
                  : () => context.read<MyBookingsCubit>().load(retryNow: true),
            ),
          if (state.unsentCancellations > 0)
            // With a saved copy the note above already has "Try again", and
            // loading sends the cancellations first. Two buttons with the
            // same label would leave the customer guessing which to press.
            if (state.savedAt == null)
              OfflineNote.withRetry(
                text: unsentText,
                margin: _noteMargin,
                onRetry: state.isBusy
                    ? null
                    : context.read<MyBookingsCubit>().sendUnsent,
              )
            else
              OfflineNote(text: unsentText, margin: _noteMargin),
          for (final upcoming in state.bookings)
            _BookingTile(
              upcoming: upcoming,
              isCancelling: upcoming.booking.id == state.cancellingId,
              // One cancellation at a time, and nothing else meanwhile.
              isLocked: state.isBusy,
              onReschedule: () => onReschedule(upcoming.booking.id),
            ),
        ],
      ),
    );
  }
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({
    required this.upcoming,
    required this.isCancelling,
    required this.isLocked,
    required this.onReschedule,
  });

  final UpcomingBooking upcoming;
  final bool isCancelling;
  final bool isLocked;
  final VoidCallback onReschedule;

  Future<void> _askAndCancel(BuildContext context, String summary) async {
    // Read before the dialog opens: the tile may be gone when it closes.
    final cubit = context.read<MyBookingsCubit>();
    final l10n = context.l10n;
    final confirmed = await askToConfirm(
      context,
      question: l10n.cancelBookingQuestion,
      detail: summary,
      confirmLabel: l10n.actionCancelBooking,
      cancelLabel: l10n.actionKeepBooking,
    );
    if (confirmed) await cubit.cancel(upcoming.booking);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = upcoming.serviceName ?? l10n.bookingServiceUnknown;
    final start = upcoming.booking.start;
    final when = l10n.bookingWhen(start, start);
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.event),
          title: Text(name),
          subtitle: Text(when),
          trailing: isCancelling
              ? const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
        ),
        // Below the tile and wrapping, so two buttons with long labels
        // also fit a narrow screen or a large font.
        Padding(
          padding: const .symmetric(horizontal: 8),
          child: OverflowBar(
            alignment: .end,
            children: [
              TextButton(
                onPressed: isLocked ? null : onReschedule,
                child: Text(l10n.actionReschedule),
              ),
              TextButton(
                onPressed: isLocked
                    ? null
                    : () => _askAndCancel(context, '$name\n$when'),
                child: Text(l10n.actionCancel),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
