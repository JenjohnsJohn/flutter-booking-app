part of 'my_bookings_cubit.dart';

/// Why the last cancellation did not go through.
enum CancelProblem {
  /// The booking starts too soon. Trying again cannot help.
  tooLate,

  /// Anything else, for example no connection. Worth another try.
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
    this.cancellingId,
    this.cancelProblem,
  });

  /// Soonest first.
  final List<UpcomingBooking> bookings;

  /// Id of the booking that is being cancelled right now, if any.
  final String? cancellingId;

  /// Set when the last cancellation failed; the list is unchanged then.
  final CancelProblem? cancelProblem;

  @override
  List<Object?> get props => [bookings, cancellingId, cancelProblem];
}

final class MyBookingsFailure extends MyBookingsState {
  const MyBookingsFailure();
}
