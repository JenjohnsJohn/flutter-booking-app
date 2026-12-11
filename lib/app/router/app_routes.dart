/// The app's locations in one place.
///
/// Paths are built here and nowhere else, so a screen is never opened with a
/// hand-written string, and a typo in a path cannot compile into the app.
abstract final class AppRoutes {
  /// The services catalogue; also the start location.
  static const String catalogue = '/';

  /// Path parameter that carries the service id.
  static const String serviceIdParam = 'serviceId';

  /// Route pattern for the details of one service.
  static const String serviceDetailsPattern = '/services/:$serviceIdParam';

  /// Location of the details of the service with [id]. The id is
  /// percent-encoded, so ids with reserved characters still round-trip.
  static String serviceDetails(String id) =>
      '/services/${Uri.encodeComponent(id)}';

  /// Route pattern for the free times of one service.
  static const String availableSlotsPattern = '$serviceDetailsPattern/times';

  /// Location of the free times of the service with [id].
  static String availableSlots(String id) => '${serviceDetails(id)}/times';

  /// Query parameter that carries the chosen start time.
  static const String startParam = 'start';

  /// Route pattern for confirming a booking.
  static const String confirmBookingPattern = '$availableSlotsPattern/confirm';

  /// Location for confirming a booking of the service with [id] at [start].
  /// The time travels as a UTC timestamp, so the location means the same
  /// instant on a device in another time zone.
  static String confirmBooking(String id, DateTime start) {
    final time = Uri.encodeQueryComponent(start.toUtc().toIso8601String());
    return '${availableSlots(id)}/confirm?$startParam=$time';
  }

  /// The customer's upcoming bookings.
  static const String bookings = '/bookings';

  /// Path parameter that carries the booking id.
  static const String bookingIdParam = 'bookingId';

  /// Route pattern for moving one booking to another time.
  static const String rescheduleBookingPattern =
      '$bookings/:$bookingIdParam/reschedule';

  /// Location for moving the booking with [id] to another time. Only the id
  /// travels in the location; the screen loads the booking itself, so a
  /// link from a reminder stays valid after the booking was moved.
  static String rescheduleBooking(String id) =>
      '$bookings/${Uri.encodeComponent(id)}/reschedule';

  /// Reads a start time written by [confirmBooking] back into local time.
  /// Returns null when [value] is missing or not a timestamp.
  static DateTime? parseStart(String? value) =>
      value == null ? null : DateTime.tryParse(value)?.toLocal();
}
