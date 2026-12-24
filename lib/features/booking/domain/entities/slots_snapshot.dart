import 'package:equatable/equatable.dart';

import 'time_slot.dart';

/// Times of one service and how current they are.
class SlotsSnapshot extends Equatable {
  const SlotsSnapshot(this.slots, {this.savedAt, this.backendBusy = false})
    : assert(
        savedAt != null || !backendBusy,
        'backendBusy says why a copy is shown; without savedAt there is '
        'no copy',
      );

  final List<TimeSlot> slots;

  /// Null when [slots] is what the backend says now.
  ///
  /// Otherwise the backend could not be reached and [slots] is the copy
  /// kept on the device: what the backend said at this moment (in the
  /// device's time zone). A time that was free then may be taken by now.
  final DateTime? savedAt;

  /// Why the copy is shown: true when the backend was reachable but asked
  /// to be left alone for a while, false when it could not be reached.
  /// Always false while [savedAt] is null. See
  /// `BookingsSnapshot.backendBusy` for why the two are told apart.
  final bool backendBusy;

  @override
  List<Object?> get props => [slots, savedAt, backendBusy];
}
