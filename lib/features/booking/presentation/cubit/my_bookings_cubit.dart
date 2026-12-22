import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/booking.dart';
import '../../domain/entities/upcoming_booking.dart';
import '../../domain/repositories/booking_repository.dart';
import '../../domain/usecases/cancel_booking.dart';
import '../../domain/usecases/get_upcoming_bookings.dart';
import '../../domain/usecases/send_unsent_cancellations.dart';
import '../../domain/usecases/watch_unsent_cancellations.dart';

part 'my_bookings_state.dart';

class MyBookingsCubit extends Cubit<MyBookingsState> {
  MyBookingsCubit(
    this._getUpcomingBookings,
    this._cancelBooking,
    this._sendUnsentCancellations,
    WatchUnsentCancellations watchUnsentCancellations,
  ) : super(const MyBookingsLoading()) {
    _unsent = watchUnsentCancellations().listen(_onUnsentChanged);
  }

  final GetUpcomingBookings _getUpcomingBookings;
  final CancelBooking _cancelBooking;
  final SendUnsentCancellations _sendUnsentCancellations;
  late final StreamSubscription<int> _unsent;

  /// Keeps [MyBookingsLoaded.unsentCancellations] right when cancellations
  /// are sent while the list is on screen, for example because the app
  /// came back to the foreground.
  ///
  /// Only the number changes. While the list loads or a booking is being
  /// cancelled the number is left alone: [load] and [cancel] set it
  /// themselves when they finish, and a cancellation that goes through at
  /// once would otherwise show "1 not sent yet" for a moment.
  void _onUnsentChanged(int count) {
    final current = state;
    if (current is! MyBookingsLoaded ||
        current.cancellingId != null ||
        current.unsentCancellations == count) {
      return;
    }
    emit(
      MyBookingsLoaded(
        current.bookings,
        unsentCancellations: count,
        savedAt: current.savedAt,
        cancelProblem: current.cancelProblem,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _unsent.cancel();
    return super.close();
  }

  /// Sends cancellations that are waiting for a connection, then loads the
  /// upcoming bookings. Safe to call again after a failure.
  ///
  /// Without a connection the bookings are the ones kept on the device,
  /// and [MyBookingsLoaded.savedAt] is set.
  Future<void> load() async {
    emit(const MyBookingsLoading());
    try {
      final unsent = await _sendUnsentCancellations();
      final upcoming = await _getUpcomingBookings();
      emit(
        MyBookingsLoaded(
          upcoming.bookings,
          unsentCancellations: unsent,
          savedAt: upcoming.savedAt,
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
    final savedAt = current.savedAt;
    emit(
      MyBookingsLoaded(
        bookings,
        unsentCancellations: unsent,
        savedAt: savedAt,
        cancellingId: booking.id,
      ),
    );
    try {
      final outcome = await _cancelBooking(booking);
      emit(
        MyBookingsLoaded(
          [
            for (final upcoming in bookings)
              if (upcoming.booking.id != booking.id) upcoming,
          ],
          unsentCancellations: outcome == .confirmed ? unsent : unsent + 1,
          savedAt: savedAt,
        ),
      );
    } on CancellationTooLateException {
      emit(
        MyBookingsLoaded(
          bookings,
          unsentCancellations: unsent,
          savedAt: savedAt,
          cancelProblem: .tooLate,
        ),
      );
    } on BookingException {
      emit(
        MyBookingsLoaded(
          bookings,
          unsentCancellations: unsent,
          savedAt: savedAt,
          cancelProblem: .failed,
        ),
      );
    }
  }
}
