/// Raw access to the schedule. Returns decoded JSON so the repository owns
/// the mapping to domain objects.
///
/// Every method may throw a [BackendBusy] when the backend answered but
/// does not take the request now, and a [BackendUnreachable] when the
/// request did not get as far as the backend. Any other exception that is
/// not named at the method means the request failed and nobody knows
/// more: the app treats it like a missing connection on the screen, and as
/// a failed attempt where it repeats a request by itself.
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

  /// Returns the customer's bookings as decoded JSON.
  Future<List<Map<String, Object?>>> fetchBookings();

  /// Cancels the booking with [bookingId]. Completes normally when there is
  /// no such booking, so a repeated request is harmless.
  Future<void> cancelBooking(String bookingId);

  /// Moves the booking with [bookingId] to [start] in one step and returns
  /// it as decoded JSON. The booking keeps its id.
  ///
  /// Throws a [SlotConflict] when the new time is not free, and a
  /// [BookingMissing] when there is no such booking. In both cases nothing
  /// has changed.
  Future<Map<String, Object?>> rescheduleBooking(
    String bookingId,
    DateTime start,
  );
}

/// The backend refused a booking because the time is not free (an HTTP 409
/// once the real API is wired in).
class SlotConflict implements Exception {
  const SlotConflict();
}

/// The backend does not know the booking (an HTTP 404 once the real API is
/// wired in).
class BookingMissing implements Exception {
  const BookingMissing();
}

/// The backend answered but does not take the request right now, and said
/// how long to stay away (an HTTP 429 or 503 with a `Retry-After` header
/// once the real API is wired in). The sample data source never throws it.
class BackendBusy implements Exception {
  const BackendBusy(this.retryAfter);

  /// How long the backend asked to be left alone.
  final Duration retryAfter;
}

/// The request did not get as far as the backend: no connection, host not
/// found, connection refused (a `SocketException` or a connect timeout
/// once the real API is wired in). The sample data source never throws it.
///
/// It has a name of its own because the app repeats cancellations by
/// itself and gives one up after a number of failed attempts. A phone
/// that is offline for a day has not failed to cancel twenty times; it
/// has not asked once.
class BackendUnreachable implements Exception {
  const BackendUnreachable([this.reason]);

  /// What the client said, for a log. Not shown to the customer.
  final String? reason;
}

/// Sample schedule used until the backend is wired in: hourly slots from
/// 9:00 to 16:00, closed on Sundays, with a fixed pattern of taken slots.
///
/// It answers in the wire format (ISO 8601 start, `is_taken` flag). All
/// services share one calendar, as in a business with a single work bay: a
/// time booked for one service is taken for every other service too.
/// Bookings are kept in memory and are gone after a restart.
class InMemoryBookingDataSource implements BookingDataSource {
  /// [run] becomes part of every booking id and tells one start of the app
  /// from the next. Leave it out to get one from the clock.
  InMemoryBookingDataSource({String? run})
    : _run = run ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  static const int _openingHour = 9;
  static const int _lastSlotHour = 16;

  /// Bookings made through [createBooking], by id, in the wire format.
  final Map<String, Map<String, Object?>> _bookings = {};

  /// A real backend never hands out an id twice. The counter below starts
  /// again with every start of the app, so the ids carry this as well:
  /// a cancellation that was kept on the device before a restart must not
  /// match a booking made after it.
  final String _run;

  /// Ids are numbered on, so the id of a cancelled booking is not reused.
  int _lastId = 0;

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

    final id = 'bkg-$_run-${++_lastId}';
    return _bookings[id] = {
      'id': id,
      'service_id': serviceId,
      'start': _wireTime(local),
    };
  }

  @override
  Future<List<Map<String, Object?>>> fetchBookings() async => [
    ..._bookings.values,
  ];

  @override
  Future<void> cancelBooking(String bookingId) async {
    _bookings.remove(bookingId);
  }

  @override
  Future<Map<String, Object?>> rescheduleBooking(
    String bookingId,
    DateTime start,
  ) async {
    final booking = _bookings[bookingId];
    if (booking == null) throw const BookingMissing();

    final local = start.toLocal();
    // Its own time counts as taken, so it is checked first: moving a
    // booking to where it already is changes nothing and is not a conflict.
    if (booking['start'] == _wireTime(local)) return booking;
    if (!_isOnSchedule(local) || !_isFree(local)) throw const SlotConflict();

    return _bookings[bookingId] = {...booking, 'start': _wireTime(local)};
  }

  static String _wireTime(DateTime time) => time.toUtc().toIso8601String();

  static bool _isOnSchedule(DateTime start) =>
      start.weekday != DateTime.sunday &&
      start.hour >= _openingHour &&
      start.hour <= _lastSlotHour &&
      start == DateTime(start.year, start.month, start.day, start.hour);

  bool _isFree(DateTime start) =>
      (start.day + start.hour) % 3 != 0 &&
      !_bookings.values.any((b) => b['start'] == _wireTime(start));
}
