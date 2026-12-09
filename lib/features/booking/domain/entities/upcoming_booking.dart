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
