import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/time_slot.dart';
import '../../domain/repositories/booking_repository.dart';
import '../../domain/usecases/get_available_slots.dart';

part 'available_slots_state.dart';

class AvailableSlotsCubit extends Cubit<AvailableSlotsState> {
  AvailableSlotsCubit(this._getAvailableSlots)
    : super(const AvailableSlotsLoading());

  final GetAvailableSlots _getAvailableSlots;

  /// Loads the free times of the service with [serviceId]. Safe to call
  /// again to retry after a failure.
  ///
  /// Without a connection, or while the backend is busy, the times of the
  /// last load are shown instead; [AvailableSlotsLoaded.savedAt] is set and
  /// [AvailableSlotsLoaded.backendBusy] says which of the two it was.
  Future<void> load(String serviceId) async {
    emit(const AvailableSlotsLoading());
    try {
      final snapshot = await _getAvailableSlots(serviceId);
      emit(
        AvailableSlotsLoaded(
          snapshot.slots,
          savedAt: snapshot.savedAt,
          backendBusy: snapshot.backendBusy,
        ),
      );
    } on BookingException {
      emit(const AvailableSlotsFailure());
    }
  }

  /// Loads the free times again while they stay on screen, for a pull on
  /// the list. No progress indicator in place of the list: the page shows
  /// its own until the future completes.
  ///
  /// When the request fails the times on screen stay, they are still the
  /// best there is. The result is dropped when [load] or another
  /// [refresh] replaced the times meanwhile.
  ///
  /// The answer can be the saved copy, when the connection went or the
  /// backend got busy after the times were loaded: the page then says so,
  /// which is more than the list it had could.
  ///
  /// Does nothing until the times are loaded.
  Future<void> refresh(String serviceId) async {
    final shown = state;
    if (shown is! AvailableSlotsLoaded) return;
    try {
      final snapshot = await _getAvailableSlots(serviceId);
      final current = state;
      if (isClosed ||
          current is! AvailableSlotsLoaded ||
          !identical(current.slots, shown.slots)) {
        return;
      }
      emit(
        AvailableSlotsLoaded(
          snapshot.slots,
          savedAt: snapshot.savedAt,
          backendBusy: snapshot.backendBusy,
        ),
      );
    } on BookingException {
      // What is on screen is still the best there is.
    }
  }
}
