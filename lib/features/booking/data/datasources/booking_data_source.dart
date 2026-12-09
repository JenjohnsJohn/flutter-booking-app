/// Raw access to the schedule. Returns decoded JSON so the repository owns
/// the mapping to domain objects.
abstract interface class BookingDataSource {
  Future<List<Map<String, Object?>>> fetchSlots(
    String serviceId, {
    required DateTime from,
    required DateTime to,
  });

  /// Creates a booking and returns it as decoded JSON.
  ///
  /// Throws a [SlotConflict] when the time is not free.
  Future<Map<String, Object?>> createBooking(String serviceId, DateTime start);
}

/// The backend refused a booking because the time is not free (an HTTP 409
/// once the real API is wired in).
class SlotConflict implements Exception {
  const SlotConflict();
}

/// Sample schedule used until the backend is wired in: hourly slots from
/// 9:00 to 16:00, closed on Sundays, with a fixed pattern of taken slots.
///
/// It answers in the wire format (ISO 8601 start, `is_taken` flag). All
/// services share one calendar, as in a business with a single work bay: a
/// time booked for one service is taken for every other service too.
/// Bookings are kept in memory and are gone after a restart.
class InMemoryBookingDataSource implements BookingDataSource {
  static const int _openingHour = 9;
  static const int _lastSlotHour = 16;

  /// Start times booked through [createBooking], as UTC instants.
  final Set<DateTime> _booked = {};

  @override
  Future<List<Map<String, Object?>>> fetchSlots(
    String serviceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    final slots = <Map<String, Object?>>[];
    // Counting days through the constructor keeps every slot on the hour
    // across a daylight-saving change; adding 24 hours would not.
    for (var offset = 0; ; offset++) {
      final day = DateTime(from.year, from.month, from.day + offset);
      if (!day.isBefore(to)) break;
      if (day.weekday == DateTime.sunday) continue;

      for (var hour = _openingHour; hour <= _lastSlotHour; hour++) {
        final start = DateTime(day.year, day.month, day.day, hour);
        if (start.isBefore(from) || !start.isBefore(to)) continue;
        slots.add({
          'start': start.toIso8601String(),
          'is_taken': !_isFree(start),
        });
      }
    }
    return slots;
  }

  @override
  Future<Map<String, Object?>> createBooking(
    String serviceId,
    DateTime start,
  ) async {
    final local = start.toLocal();
    if (!_isOnSchedule(local) || !_isFree(local)) throw const SlotConflict();

    _booked.add(local.toUtc());
    return {
      'id': 'bkg-${_booked.length}',
      'service_id': serviceId,
      'start': local.toUtc().toIso8601String(),
    };
  }

  static bool _isOnSchedule(DateTime start) =>
      start.weekday != DateTime.sunday &&
      start.hour >= _openingHour &&
      start.hour <= _lastSlotHour &&
      start == DateTime(start.year, start.month, start.day, start.hour);

  bool _isFree(DateTime start) =>
      (start.day + start.hour) % 3 != 0 && !_booked.contains(start.toUtc());
}
