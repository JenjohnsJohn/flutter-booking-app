import 'package:equatable/equatable.dart';

import 'booking.dart';

/// The customer's bookings and how current they are.
class BookingsSnapshot extends Equatable {
  const BookingsSnapshot(
    this.bookings, {
    this.savedAt,
    this.backendBusy = false,
  }) : assert(
         savedAt != null || !backendBusy,
         'backendBusy says why a copy is shown; without savedAt there is '
         'no copy',
       );

  /// Past bookings included, in no particular order.
  final List<Booking> bookings;

  /// Null when [bookings] is what the backend says now.
  ///
  /// Otherwise the backend could not be reached and [bookings] is the copy
  /// kept on the device: what the backend said at this moment (in the
  /// device's time zone), plus what the customer has changed on this device
  /// since.
  final DateTime? savedAt;

  /// Why the copy is shown: true when the backend was reachable but asked
  /// to be left alone for a while, false when it could not be reached.
  /// Always false while [savedAt] is null.
  ///
  /// For the customer these are different things to hear. "No connection"
  /// sends them to their Wi-Fi settings; a busy server only asks them to
  /// wait.
  final bool backendBusy;

  @override
  List<Object?> get props => [bookings, savedAt, backendBusy];
}
