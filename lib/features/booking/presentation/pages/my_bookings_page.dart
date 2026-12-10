import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../../domain/entities/upcoming_booking.dart';
import '../../domain/usecases/cancel_booking.dart';
import '../cubit/my_bookings_cubit.dart';

/// Lists the customer's upcoming bookings and lets them cancel one.
class MyBookingsPage extends StatelessWidget {
  const MyBookingsPage({required this.onBrowseServices, super.key});

  /// Called when a customer without bookings wants to see what can be
  /// booked.
  final VoidCallback onBrowseServices;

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
          MyBookingsLoaded(:final bookings) when bookings.isEmpty => _Message(
            text: l10n.bookingsEmpty,
            actionLabel: l10n.actionBrowseServices,
            onAction: onBrowseServices,
          ),
          MyBookingsLoaded() => _BookingList(state: state),
          MyBookingsFailure() => _Message(
            text: l10n.bookingsLoadFailed,
            actionLabel: l10n.actionRetry,
            onAction: context.read<MyBookingsCubit>().load,
          ),
        },
      ),
    );
  }
}

class _BookingList extends StatelessWidget {
  const _BookingList({required this.state});

  final MyBookingsLoaded state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final problem = switch (state.cancelProblem) {
      null => null,
      .tooLate => l10n.cancelBookingTooLate(CancelBooking.notice.inHours),
      .failed => l10n.cancelBookingFailed,
    };
    return ListView(
      padding: const .symmetric(vertical: 8),
      children: [
        if (problem != null) _Problem(text: problem),
        for (final upcoming in state.bookings)
          _BookingTile(
            upcoming: upcoming,
            isCancelling: upcoming.booking.id == state.cancellingId,
            // One cancellation at a time.
            canCancel: state.cancellingId == null,
          ),
      ],
    );
  }
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({
    required this.upcoming,
    required this.isCancelling,
    required this.canCancel,
  });

  final UpcomingBooking upcoming;
  final bool isCancelling;
  final bool canCancel;

  Future<void> _askAndCancel(BuildContext context, String summary) async {
    // Read before the dialog opens: the tile may be gone when it closes.
    final cubit = context.read<MyBookingsCubit>();
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cancelBookingQuestion),
        content: Text(summary),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionKeepBooking),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.actionCancelBooking),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await cubit.cancel(upcoming.booking);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = upcoming.serviceName ?? l10n.bookingServiceUnknown;
    final start = upcoming.booking.start;
    final when = l10n.bookingWhen(start, start);
    return ListTile(
      leading: const Icon(Icons.event),
      title: Text(name),
      subtitle: Text(when),
      trailing: isCancelling
          ? const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : TextButton(
              onPressed: canCancel
                  ? () => _askAndCancel(context, '$name\n$when')
                  : null,
              child: Text(l10n.actionCancel),
            ),
    );
  }
}

/// Says above the list why the last cancellation did not go through.
class _Problem extends StatelessWidget {
  const _Problem({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const .fromLTRB(16, 8, 16, 8),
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
    required this.actionLabel,
    required this.onAction,
  });

  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const .all(24),
        child: Column(
          mainAxisSize: .min,
          children: [
            Text(text, textAlign: .center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
