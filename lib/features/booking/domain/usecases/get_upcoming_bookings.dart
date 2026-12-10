import '../../../catalogue/domain/repositories/catalogue_repository.dart';
import '../entities/upcoming_booking.dart';
import '../repositories/booking_repository.dart';

/// Returns the customer's bookings that have not started yet, soonest
/// first, each with the name of its service.
///
/// The names come from the catalogue, retired services included: a service
/// that can no longer be booked may still have bookings. They are an extra,
/// so when the catalogue cannot be loaded the bookings are returned without
/// names instead of not at all.
class GetUpcomingBookings {
  const GetUpcomingBookings(
    this._bookings,
    this._catalogue, {
    this._now = DateTime.now,
  });

  final BookingRepository _bookings;
  final CatalogueRepository _catalogue;

  /// The clock. A parameter so tests can fix the current time.
  final DateTime Function() _now;

  /// Throws a [BookingException] when the bookings cannot be loaded.
  Future<List<UpcomingBooking>> call() async {
    final (bookings, names) = await (_bookings.getBookings(), _names()).wait;
    final now = _now();

    final upcoming = [
      for (final booking in bookings)
        if (booking.start.isAfter(now))
          UpcomingBooking(
            booking: booking,
            serviceName: names[booking.serviceId],
          ),
    ];
    return upcoming..sort((a, b) => a.booking.start.compareTo(b.booking.start));
  }

  Future<Map<String, String>> _names() async {
    try {
      final services = await _catalogue.getServices();
      return {for (final service in services) service.id: service.name};
    } on CatalogueException {
      return const {};
    }
  }
}
