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
  Future<void> load(String serviceId) async {
    emit(const AvailableSlotsLoading());
    try {
      emit(AvailableSlotsLoaded(await _getAvailableSlots(serviceId)));
    } on BookingException {
      emit(const AvailableSlotsFailure());
    }
  }
}
