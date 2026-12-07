part of 'available_slots_cubit.dart';

sealed class AvailableSlotsState extends Equatable {
  const AvailableSlotsState();

  @override
  List<Object?> get props => [];
}

final class AvailableSlotsLoading extends AvailableSlotsState {
  const AvailableSlotsLoading();
}

/// The schedule was loaded. [slots] is sorted by start time and is empty
/// when nothing is free.
final class AvailableSlotsLoaded extends AvailableSlotsState {
  const AvailableSlotsLoaded(this.slots);

  final List<TimeSlot> slots;

  @override
  List<Object?> get props => [slots];
}

final class AvailableSlotsFailure extends AvailableSlotsState {
  const AvailableSlotsFailure();
}
