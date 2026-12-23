import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/l10n.dart';
import '../cubit/confirm_booking_cubit.dart';

/// Shows the chosen time, books it on request and shows the outcome.
class ConfirmBookingPage extends StatelessWidget {
  const ConfirmBookingPage({
    required this.serviceId,
    required this.start,
    required this.onDone,
    required this.onChooseAnotherTime,
    super.key,
  });

  final String serviceId;

  /// The time the customer picked, in the device's time zone.
  final DateTime start;

  /// Called when the customer leaves the screen after a successful booking.
  final VoidCallback onDone;

  /// Called when the time turned out to be unavailable and the customer
  /// wants to pick a different one.
  final VoidCallback onChooseAnotherTime;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.confirmBookingTitle)),
      body: Center(
        // In the middle while it fits; with large text on a small screen it
        // scrolls instead of being cut off.
        child: SingleChildScrollView(
          padding: const .all(24),
          child: BlocBuilder<ConfirmBookingCubit, ConfirmBookingState>(
            builder: (context, state) => switch (state) {
              ConfirmBookingConfirmed(:final booking) => _Outcome(
                icon: Icons.check_circle_outline,
                message: l10n.bookingConfirmed,
                start: booking.start,
                actionLabel: l10n.actionDone,
                onAction: onDone,
              ),
              ConfirmBookingSlotUnavailable() => _Outcome(
                icon: Icons.event_busy,
                message: l10n.slotNoLongerAvailable,
                actionLabel: l10n.actionChooseAnotherTime,
                onAction: onChooseAnotherTime,
              ),
              ConfirmBookingReady() ||
              ConfirmBookingSubmitting() ||
              ConfirmBookingFailure() => _Summary(
                start: start,
                isSubmitting: state is ConfirmBookingSubmitting,
                hasFailed: state is ConfirmBookingFailure,
                onConfirm: () => context.read<ConfirmBookingCubit>().confirm(
                  serviceId,
                  start,
                ),
              ),
            },
          ),
        ),
      ),
    );
  }
}

/// The chosen time with the button that books it.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.start,
    required this.isSubmitting,
    required this.hasFailed,
    required this.onConfirm,
  });

  final DateTime start;
  final bool isSubmitting;
  final bool hasFailed;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: .min,
      children: [
        _When(start: start),
        if (hasFailed) ...[
          const SizedBox(height: 16),
          Text(
            l10n.bookingFailed,
            textAlign: .center,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const SizedBox(height: 24),
        if (isSubmitting)
          const CircularProgressIndicator()
        else
          FilledButton(
            onPressed: onConfirm,
            child: Text(
              hasFailed ? l10n.actionRetry : l10n.actionConfirmBooking,
            ),
          ),
      ],
    );
  }
}

/// How the attempt ended, with the one thing the customer can do next.
class _Outcome extends StatelessWidget {
  const _Outcome({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.start,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  /// The booked time; left out when there is no booking to show.
  final DateTime? start;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: .min,
      children: [
        // Decoration: the sentence below says the same.
        ExcludeSemantics(
          child: Icon(icon, size: 48, color: theme.colorScheme.primary),
        ),
        const SizedBox(height: 16),
        Text(message, textAlign: .center, style: theme.textTheme.titleMedium),
        if (start case final start?) ...[
          const SizedBox(height: 16),
          _When(start: start),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: onAction, child: Text(actionLabel)),
      ],
    );
  }
}

/// Day and start time of an appointment.
class _When extends StatelessWidget {
  const _When({required this.start});

  final DateTime start;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: .min,
      children: [
        Text(l10n.slotDay(start), textAlign: .center),
        const SizedBox(height: 4),
        Text(l10n.slotTime(start), style: textTheme.headlineMedium),
      ],
    );
  }
}
