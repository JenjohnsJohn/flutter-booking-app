part of 'my_bookings_cubit.dart';

/// Why the last cancellation did not go through.
enum CancelProblem {
  /// The booking starts too soon. Trying again cannot help.
  tooLate,

  /// The cancellation could not even be kept on the device. Worth another
  /// try. (No connection is not a problem: see
  /// [MyBookingsLoaded.unsentCancellations].)
  failed,
}

sealed class MyBookingsState extends Equatable {
  const MyBookingsState();

  @override
  List<Object?> get props => [];
}

final class MyBookingsLoading extends MyBookingsState {
  const MyBookingsLoading();
}

final class MyBookingsLoaded extends MyBookingsState {
  const MyBookingsLoaded(
    this.bookings, {
    this.unsentCancellations = 0,
    this.cancellingId,
    this.cancelProblem,
  });

  /// Soonest first.
  final List<UpcomingBooking> bookings;

  /// How many cancellations wait for a connection. Their bookings are not
  /// in [bookings] any more.
  final int unsentCancellations;

  /// Id of the booking that is being cancelled right now, if any.
  final String? cancellingId;

  /// Set when the last cancellation failed; the list is unchanged then.
  final CancelProblem? cancelProblem;

  @override
  List<Object?> get props => [
    bookings,
    unsentCancellations,
    cancellingId,
    cancelProblem,
  ];
}

final class MyBookingsFailure extends MyBookingsState {
  const MyBookingsFailure();
}
