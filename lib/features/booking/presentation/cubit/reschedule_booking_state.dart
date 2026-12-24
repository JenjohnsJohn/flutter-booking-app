part of 'reschedule_booking_cubit.dart';

/// Why the last attempt to move the booking did not go through.
enum RescheduleProblem {
  /// The chosen time was taken or is now too close. Another time can work.
  slotUnavailable,

  /// The booking starts too soon to be moved. Trying again cannot help.
  tooLate,

  /// Anything else, for example no connection. Worth another try.
  failed,
}

sealed class RescheduleBookingState extends Equatable {
  const RescheduleBookingState();

  @override
  List<Object?> get props => [];
}

final class RescheduleBookingLoading extends RescheduleBookingState {
  const RescheduleBookingLoading();
}

/// The booking or the free times could not be loaded.
final class RescheduleBookingLoadFailure extends RescheduleBookingState {
  const RescheduleBookingLoadFailure();
}

/// There is no upcoming booking with this id: it was cancelled, has
/// started, or the link is wrong.
final class RescheduleBookingNotFound extends RescheduleBookingState {
  const RescheduleBookingNotFound();
}

/// The customer sees the booking and the times it can be moved to.
final class RescheduleBookingReady extends RescheduleBookingState {
  const RescheduleBookingReady({
    required this.upcoming,
    required this.slots,
    this.slotsSavedAt,
    this.slotsBackendBusy = false,
    this.movingTo,
    this.problem,
  });

  /// The booking as it is now.
  final UpcomingBooking upcoming;

  /// Free times of the booked service, earliest first.
  final List<TimeSlot> slots;

  /// Null when [slots] is what the backend says now. Otherwise there was no
  /// connection or the backend was busy, and [slots] is what was free when
  /// the times were last loaded, at this moment.
  final DateTime? slotsSavedAt;

  /// True when [slots] is the saved copy because the backend asked to be
  /// left alone, not because it could not be reached. False while
  /// [slotsSavedAt] is null.
  final bool slotsBackendBusy;

  /// The time the booking is being moved to right now, if any.
  final DateTime? movingTo;

  /// Set when the last attempt failed; the booking is unchanged then.
  final RescheduleProblem? problem;

  @override
  List<Object?> get props => [
    upcoming,
    slots,
    slotsSavedAt,
    slotsBackendBusy,
    movingTo,
    problem,
  ];
}

/// The booking was moved. [booking] carries the new time.
final class RescheduleBookingDone extends RescheduleBookingState {
  const RescheduleBookingDone(this.booking);

  final Booking booking;

  @override
  List<Object?> get props => [booking];
}
