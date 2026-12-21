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
  const AvailableSlotsLoaded(this.slots, {this.savedAt});

  final List<TimeSlot> slots;

  /// Null when [slots] is what the backend says now. Otherwise there was no
  /// connection, and [slots] is what was free when the times were last
  /// loaded, at this moment.
  final DateTime? savedAt;

  @override
  List<Object?> get props => [slots, savedAt];
}

final class AvailableSlotsFailure extends AvailableSlotsState {
  const AvailableSlotsFailure();
}
