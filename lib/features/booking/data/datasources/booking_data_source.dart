/// Raw access to the schedule. Returns decoded JSON so the repository owns
/// the mapping to domain objects.
abstract interface class BookingDataSource {
  Future<List<Map<String, Object?>>> fetchSlots(
    String serviceId, {
    required DateTime from,
    required DateTime to,
  });
}

/// Sample schedule used until the backend is wired in: hourly slots from
/// 9:00 to 16:00, closed on Sundays, with a fixed pattern of taken slots.
///
/// It answers in the wire format (ISO 8601 start, `is_taken` flag) and is
/// the same for every service.
class InMemoryBookingDataSource implements BookingDataSource {
  const InMemoryBookingDataSource();

  static const int _openingHour = 9;
  static const int _lastSlotHour = 16;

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
          'is_taken': (day.day + hour) % 3 == 0,
        });
      }
    }
    return slots;
  }
}
