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
    this.unsentBackendBusy = false,
    this.savedAt,
    this.backendBusy = false,
    this.cancellingId,
    this.cancelProblem,
    this.isSendingUnsent = false,
  });

  /// Soonest first.
  final List<UpcomingBooking> bookings;

  /// How many cancellations wait for a connection. Their bookings are not
  /// in [bookings] any more.
  final int unsentCancellations;

  /// True when the cancellations wait because the backend asked to be left
  /// alone for a while, false when they wait for a connection. As it was
  /// when the backend was last asked; false while nothing waits.
  final bool unsentBackendBusy;

  /// Set when the backend could not be reached: [bookings] is then the
  /// copy kept on the device, and this is when the backend was last asked.
  final DateTime? savedAt;

  /// True when the copy is shown because the backend asked to be left
  /// alone for a while, false when it could not be reached. False while
  /// [savedAt] is null.
  final bool backendBusy;

  /// Id of the booking that is being cancelled right now, if any.
  final String? cancellingId;

  /// Set when the last cancellation failed; the list is unchanged then.
  final CancelProblem? cancelProblem;

  /// True while the waiting cancellations are being sent because the
  /// customer asked for it. Nothing else can be started meanwhile.
  final bool isSendingUnsent;

  /// True while a request runs whose result another action would drop or
  /// spoil: a cancellation, or sending the waiting ones.
  bool get isBusy => cancellingId != null || isSendingUnsent;

  @override
  List<Object?> get props => [
    bookings,
    unsentCancellations,
    unsentBackendBusy,
    savedAt,
    backendBusy,
    cancellingId,
    cancelProblem,
    isSendingUnsent,
  ];
}

final class MyBookingsFailure extends MyBookingsState {
  const MyBookingsFailure();
}
