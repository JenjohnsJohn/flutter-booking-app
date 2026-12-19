import 'package:equatable/equatable.dart';

import 'booking.dart';

/// A booking that still lies ahead, with what the "my bookings" screen needs
/// to show it.
class UpcomingBooking extends Equatable {
  const UpcomingBooking({required this.booking, this.serviceName});

  final Booking booking;

  /// Name of the booked service, or null when it could not be looked up.
  final String? serviceName;

  @override
  List<Object?> get props => [booking, serviceName];
}

/// The bookings that still lie ahead, soonest first, and how current they
/// are.
class UpcomingBookings extends Equatable {
  const UpcomingBookings(this.bookings, {this.savedAt});

  final List<UpcomingBooking> bookings;

  /// Null when this is what the backend says now; otherwise the moment the
  /// backend was last reached, and [bookings] is the copy kept on the
  /// device since.
  final DateTime? savedAt;

  @override
  List<Object?> get props => [bookings, savedAt];
}
