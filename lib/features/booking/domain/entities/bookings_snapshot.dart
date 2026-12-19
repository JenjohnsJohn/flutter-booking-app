import 'package:equatable/equatable.dart';

import 'booking.dart';

/// The customer's bookings and how current they are.
class BookingsSnapshot extends Equatable {
  const BookingsSnapshot(this.bookings, {this.savedAt});

  /// Past bookings included, in no particular order.
  final List<Booking> bookings;

  /// Null when [bookings] is what the backend says now.
  ///
  /// Otherwise the backend could not be reached and [bookings] is the copy
  /// kept on the device: what the backend said at this moment (in the
  /// device's time zone), plus what the customer has changed on this device
  /// since.
  final DateTime? savedAt;

  @override
  List<Object?> get props => [bookings, savedAt];
}
