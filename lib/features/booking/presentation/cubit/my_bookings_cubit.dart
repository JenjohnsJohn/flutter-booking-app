import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/booking.dart';
import '../../domain/entities/upcoming_booking.dart';
import '../../domain/repositories/booking_repository.dart';
import '../../domain/usecases/cancel_booking.dart';
import '../../domain/usecases/get_upcoming_bookings.dart';

part 'my_bookings_state.dart';

class MyBookingsCubit extends Cubit<MyBookingsState> {
  MyBookingsCubit(this._getUpcomingBookings, this._cancelBooking)
    : super(const MyBookingsLoading());

  final GetUpcomingBookings _getUpcomingBookings;
  final CancelBooking _cancelBooking;

  /// Loads the upcoming bookings. Safe to call again after a failure.
  Future<void> load() async {
    emit(const MyBookingsLoading());
    try {
      emit(MyBookingsLoaded(await _getUpcomingBookings()));
    } on BookingException {
      emit(const MyBookingsFailure());
    }
  }

  /// Cancels [booking] and takes it off the list.
  ///
  /// Does nothing while another cancellation is running. When it fails the
  /// list stays as it is and the state says why.
  Future<void> cancel(Booking booking) async {
    final current = state;
    if (current is! MyBookingsLoaded || current.cancellingId != null) return;

    final bookings = current.bookings;
    emit(MyBookingsLoaded(bookings, cancellingId: booking.id));
    try {
      await _cancelBooking(booking);
      emit(
        MyBookingsLoaded([
          for (final upcoming in bookings)
            if (upcoming.booking.id != booking.id) upcoming,
        ]),
      );
    } on CancellationTooLateException {
      emit(MyBookingsLoaded(bookings, cancelProblem: .tooLate));
    } on BookingException {
      emit(MyBookingsLoaded(bookings, cancelProblem: .failed));
    }
  }
}
