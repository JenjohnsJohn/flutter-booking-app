import 'package:equatable/equatable.dart';

import 'time_slot.dart';

/// Times of one service and how current they are.
class SlotsSnapshot extends Equatable {
  const SlotsSnapshot(this.slots, {this.savedAt});

  final List<TimeSlot> slots;

  /// Null when [slots] is what the backend says now.
  ///
  /// Otherwise the backend could not be reached and [slots] is the copy
  /// kept on the device: what the backend said at this moment (in the
  /// device's time zone). A time that was free then may be taken by now.
  final DateTime? savedAt;

  @override
  List<Object?> get props => [slots, savedAt];
}
