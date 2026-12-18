import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/booking.dart';
import '../../domain/entities/upcoming_booking.dart';
import '../../domain/repositories/booking_repository.dart';
import '../../domain/usecases/cancel_booking.dart';
import '../../domain/usecases/get_upcoming_bookings.dart';
import '../../domain/usecases/send_unsent_cancellations.dart';

part 'my_bookings_state.dart';

class MyBookingsCubit extends Cubit<MyBookingsState> {
  MyBookingsCubit(
    this._getUpcomingBookings,
    this._cancelBooking,
    this._sendUnsentCancellations,
  ) : super(const MyBookingsLoading());

  final GetUpcomingBookings _getUpcomingBookings;
  final CancelBooking _cancelBooking;
  final SendUnsentCancellations _sendUnsentCancellations;

  /// Sends cancellations that are waiting for a connection, then loads the
  /// upcoming bookings. Safe to call again after a failure.
  Future<void> load() async {
    emit(const MyBookingsLoading());
    try {
      final unsent = await _sendUnsentCancellations();
      emit(
        MyBookingsLoaded(
          await _getUpcomingBookings(),
          unsentCancellations: unsent,
        ),
      );
    } on BookingException {
      emit(const MyBookingsFailure());
    }
  }

  /// Cancels [booking] and takes it off the list.
  ///
  /// Without a connection the booking leaves the list all the same and is
  /// counted in [MyBookingsLoaded.unsentCancellations] until it was sent.
  ///
  /// Does nothing while another cancellation is running. When it fails the
  /// list stays as it is and the state says why.
  Future<void> cancel(Booking booking) async {
    final current = state;
    if (current is! MyBookingsLoaded || current.cancellingId != null) return;

    final bookings = current.bookings;
    final unsent = current.unsentCancellations;
    emit(
      MyBookingsLoaded(
        bookings,
        unsentCancellations: unsent,
        cancellingId: booking.id,
      ),
    );
    try {
      final outcome = await _cancelBooking(booking);
      emit(
        MyBookingsLoaded([
          for (final upcoming in bookings)
            if (upcoming.booking.id != booking.id) upcoming,
        ], unsentCancellations: outcome == .confirmed ? unsent : unsent + 1),
      );
    } on CancellationTooLateException {
      emit(
        MyBookingsLoaded(
          bookings,
          unsentCancellations: unsent,
          cancelProblem: .tooLate,
        ),
      );
    } on BookingException {
      emit(
        MyBookingsLoaded(
          bookings,
          unsentCancellations: unsent,
          cancelProblem: .failed,
        ),
      );
    }
  }
}
