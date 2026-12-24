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
  const AvailableSlotsLoaded(
    this.slots, {
    this.savedAt,
    this.backendBusy = false,
  });

  final List<TimeSlot> slots;

  /// Null when [slots] is what the backend says now. Otherwise there was no
  /// connection or the backend was busy, and [slots] is what was free when
  /// the times were last loaded, at this moment.
  final DateTime? savedAt;

  /// True when [slots] is the saved copy because the backend asked to be
  /// left alone, not because it could not be reached. False while
  /// [savedAt] is null.
  final bool backendBusy;

  @override
  List<Object?> get props => [slots, savedAt, backendBusy];
}

final class AvailableSlotsFailure extends AvailableSlotsState {
  const AvailableSlotsFailure();
}
