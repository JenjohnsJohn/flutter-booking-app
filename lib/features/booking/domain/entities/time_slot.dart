import 'package:equatable/equatable.dart';

/// A start time at which a service can be booked.
class TimeSlot extends Equatable {
  const TimeSlot({required this.start, this.isTaken = false});

  /// When the appointment begins, in the device's time zone.
  final DateTime start;

  /// Taken slots stay in the schedule so the backend can describe a whole
  /// day, but they cannot be booked.
  final bool isTaken;

  @override
  List<Object?> get props => [start, isTaken];
}
