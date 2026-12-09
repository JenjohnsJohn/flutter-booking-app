import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/booking.dart';
import '../../domain/repositories/booking_repository.dart';
import '../../domain/usecases/book_slot.dart';

part 'confirm_booking_state.dart';

class ConfirmBookingCubit extends Cubit<ConfirmBookingState> {
  ConfirmBookingCubit(this._bookSlot) : super(const ConfirmBookingReady());

  final BookSlot _bookSlot;

  /// Books [start] for the service with [serviceId].
  ///
  /// Does nothing while a request is running or after the booking was made,
  /// so a second tap cannot book twice. Safe to call again after a failure.
  Future<void> confirm(String serviceId, DateTime start) async {
    if (state is ConfirmBookingSubmitting || state is ConfirmBookingConfirmed) {
      return;
    }
    emit(const ConfirmBookingSubmitting());
    try {
      emit(ConfirmBookingConfirmed(await _bookSlot(serviceId, start)));
    } on SlotUnavailableException {
      emit(const ConfirmBookingSlotUnavailable());
    } on BookingException {
      emit(const ConfirmBookingFailure());
    }
  }
}
