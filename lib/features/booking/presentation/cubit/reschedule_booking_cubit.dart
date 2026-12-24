import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/booking.dart';
import '../../domain/entities/time_slot.dart';
import '../../domain/entities/upcoming_booking.dart';
import '../../domain/repositories/booking_repository.dart';
import '../../domain/usecases/get_available_slots.dart';
import '../../domain/usecases/get_upcoming_bookings.dart';
import '../../domain/usecases/reschedule_booking.dart';

part 'reschedule_booking_state.dart';

class RescheduleBookingCubit extends Cubit<RescheduleBookingState> {
  RescheduleBookingCubit(
    this._getUpcomingBookings,
    this._getAvailableSlots,
    this._rescheduleBooking,
  ) : super(const RescheduleBookingLoading());

  final GetUpcomingBookings _getUpcomingBookings;
  final GetAvailableSlots _getAvailableSlots;
  final RescheduleBooking _rescheduleBooking;

  /// Loads the booking with [bookingId] and the free times of its service.
  /// Safe to call again after a failure.
  ///
  /// Without a connection, or while the backend is busy, the times of the
  /// last load are shown instead; [RescheduleBookingReady.slotsSavedAt] is
  /// set and [RescheduleBookingReady.slotsBackendBusy] says which of the
  /// two it was.
  Future<void> load(String bookingId) async {
    emit(const RescheduleBookingLoading());
    try {
      final upcoming = (await _getUpcomingBookings()).bookings
          .where((upcoming) => upcoming.booking.id == bookingId)
          .firstOrNull;
      if (upcoming == null) {
        emit(const RescheduleBookingNotFound());
        return;
      }
      final free = await _getAvailableSlots(upcoming.booking.serviceId);
      emit(
        RescheduleBookingReady(
          upcoming: upcoming,
          slots: free.slots,
          slotsSavedAt: free.savedAt,
          slotsBackendBusy: free.backendBusy,
        ),
      );
    } on BookingException {
      emit(const RescheduleBookingLoadFailure());
    }
  }

  /// Moves the booking to [slot].
  ///
  /// Does nothing while another move is running. When it fails the booking
  /// is unchanged and the state says why; a time that turned out to be
  /// taken leaves the list.
  Future<void> reschedule(TimeSlot slot) async {
    final current = state;
    if (current is! RescheduleBookingReady || current.movingTo != null) return;

    final RescheduleBookingReady(
      :upcoming,
      :slots,
      :slotsSavedAt,
      :slotsBackendBusy,
    ) = current;
    emit(
      RescheduleBookingReady(
        upcoming: upcoming,
        slots: slots,
        slotsSavedAt: slotsSavedAt,
        slotsBackendBusy: slotsBackendBusy,
        movingTo: slot.start,
      ),
    );
    try {
      emit(
        RescheduleBookingDone(
          await _rescheduleBooking(upcoming.booking, slot.start),
        ),
      );
    } on SlotUnavailableException {
      emit(
        RescheduleBookingReady(
          upcoming: upcoming,
          slots: [
            for (final other in slots)
              if (other != slot) other,
          ],
          slotsSavedAt: slotsSavedAt,
          slotsBackendBusy: slotsBackendBusy,
          problem: .slotUnavailable,
        ),
      );
    } on RescheduleTooLateException {
      emit(
        RescheduleBookingReady(
          upcoming: upcoming,
          slots: slots,
          slotsSavedAt: slotsSavedAt,
          slotsBackendBusy: slotsBackendBusy,
          problem: .tooLate,
        ),
      );
    } on BookingNotFoundException {
      emit(const RescheduleBookingNotFound());
    } on BookingException {
      emit(
        RescheduleBookingReady(
          upcoming: upcoming,
          slots: slots,
          slotsSavedAt: slotsSavedAt,
          slotsBackendBusy: slotsBackendBusy,
          problem: .failed,
        ),
      );
    }
  }
}
