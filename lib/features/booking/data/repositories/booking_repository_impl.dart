import '../../domain/entities/booking.dart';
import '../../domain/entities/bookings_snapshot.dart';
import '../../domain/entities/slots_snapshot.dart';
import '../../domain/entities/time_slot.dart';
import '../../domain/entities/unsent_cancellations.dart';
import '../../domain/repositories/booking_repository.dart';
import '../datasources/booking_data_source.dart';
import '../local/bookings_cache.dart';
import '../local/slots_cache.dart';
import '../sync/backend_pause.dart';
import '../sync/cancellation_outbox.dart';

class BookingRepositoryImpl implements BookingRepository {
  const BookingRepositoryImpl(
    this._dataSource,
    this._cancellations,
    this._cache,
    this._slotsCache,
    this._pause, {
    this._now = DateTime.now,
  });

  final BookingDataSource _dataSource;
  final CancellationOutbox _cancellations;

  /// The backend's last answer to "which bookings?", for the time without
  /// a connection. Bookings made, moved or cancelled on this device are
  /// written through to it.
  final BookingsCache _cache;

  /// The backend's last answer to "which times?" for each service, for the
  /// time without a connection.
  final SlotsCache _slotsCache;

  /// On while the backend has asked to be left alone. The same object the
  /// [CancellationOutbox] has, so it does not matter which request got
  /// that answer.
  final BackendPause _pause;

  /// The clock. A parameter so tests can fix the current time.
  final DateTime Function() _now;

  /// Sends [request], unless the backend has asked to be left alone: then
  /// nothing is sent and the caller gets the [BackendBusy] it would get
  /// from the backend, with the time that is left. A busy answer to
  /// [request] starts that time, for every request and for the
  /// cancellations that wait.
  ///
  /// A [BackendBusy] is an exception like the one for "not reachable", so
  /// reading falls back to the copy on the device and a booking fails as
  /// it would without a connection.
  Future<T> _ask<T>(Future<T> Function() request) async {
    if (_pause.remaining case final left?) throw BackendBusy(left);
    try {
      return await request();
    } on BackendBusy catch (busy) {
      _pause.start(busy.retryAfter);
      rethrow;
    }
  }

  @override
  Future<SlotsSnapshot> getSlots(
    String serviceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final List<Map<String, Object?>> payload;
      try {
        payload = await _ask(
          () => _dataSource.fetchSlots(serviceId, from: from, to: to),
        );
      } on Exception catch (error) {
        // Not reachable or busy. The copy on the device is the next best
        // answer; without one this is the failure it always was. The copy
        // covers the week that was asked for back then, so the caller sees
        // what it holds instead of a cut to [from] and [to].
        final copy = await _slotsCache.read(serviceId);
        if (copy == null) rethrow;
        return SlotsSnapshot(
          _slotsFromJson(copy.slots),
          savedAt: copy.savedAt.toLocal(),
          backendBusy: error is BackendBusy,
        );
      }
      final snapshot = SlotsSnapshot(_slotsFromJson(payload));
      // Kept only after it could be read, so a bad answer never replaces a
      // good copy.
      await _slotsCache.write(serviceId, (savedAt: _now(), slots: payload));
      return snapshot;
    } on FormatException catch (error) {
      throw BookingException('Malformed schedule response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not load the schedule', cause: error);
    }
  }

  @override
  Future<Booking> book(String serviceId, DateTime start) async {
    try {
      final json = await _ask(
        () => _dataSource.createBooking(serviceId, start),
      );
      final booking = _bookingFromJson(json);
      await _updateCopy((bookings) => bookings.add(json));
      await _takeInCopy(booking);
      return booking;
    } on SlotConflict {
      throw const SlotUnavailableException();
    } on FormatException catch (error) {
      throw BookingException('Malformed booking response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not create the booking', cause: error);
    }
  }

  @override
  Future<BookingsSnapshot> getBookings() async {
    try {
      final List<Map<String, Object?>> payload;
      try {
        payload = await _ask(_dataSource.fetchBookings);
      } on Exception catch (error) {
        // Not reachable or busy. The copy on the device is the next best
        // answer; without one this is the failure it always was. Which of
        // the two it was goes along, so the screen does not say "no
        // connection" about a backend that answered.
        final copy = await _cache.read();
        if (copy == null) rethrow;
        return await _snapshot(
          copy.bookings,
          savedAt: copy.savedAt.toLocal(),
          backendBusy: error is BackendBusy,
        );
      }
      final snapshot = await _snapshot(payload);
      // Kept only after it could be read, so a bad answer never replaces a
      // good copy.
      await _cache.write((savedAt: _now(), bookings: payload));
      return snapshot;
    } on FormatException catch (error) {
      throw BookingException('Malformed bookings response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not load the bookings', cause: error);
    }
  }

  Future<BookingsSnapshot> _snapshot(
    List<Map<String, Object?>> payload, {
    DateTime? savedAt,
    bool backendBusy = false,
  }) async {
    // Read after the request: a cancellation made while it was running
    // must not bring its booking back into the list.
    final cancelled = await _cancellations.pendingBookingIds();
    return BookingsSnapshot(
      [
        for (final json in payload)
          if (_bookingFromJson(json) case final booking
              when !cancelled.contains(booking.id))
            booking,
      ],
      savedAt: savedAt,
      backendBusy: backendBusy,
    );
  }

  /// Applies a change made on this device to the copy of the bookings, so
  /// the copy does not contradict what the customer has just done. Its
  /// `savedAt` stays: that is still when the backend was last asked for
  /// the whole list.
  Future<void> _updateCopy(
    void Function(List<Map<String, Object?>> bookings) change,
  ) async {
    final copy = await _cache.read();
    if (copy == null) return;
    final bookings = [...copy.bookings];
    change(bookings);
    await _cache.write((savedAt: copy.savedAt, bookings: bookings));
  }

  /// Marks the time of a booking made or moved on this device as taken in
  /// the copy of its service's times, so the copy does not offer the
  /// customer their own appointment again. The time a moved booking gave
  /// up stays taken in the copy: whether it is free again is for the
  /// backend to say.
  Future<void> _takeInCopy(Booking booking) async {
    final copy = await _slotsCache.read(booking.serviceId);
    if (copy == null) return;
    bool isBooked(Map<String, Object?> json) => switch (json['start']) {
      final String start =>
        DateTime.tryParse(start)?.isAtSameMomentAs(booking.start) ?? false,
      _ => false,
    };
    await _slotsCache.write(booking.serviceId, (
      savedAt: copy.savedAt,
      slots: [
        for (final json in copy.slots)
          isBooked(json) ? {...json, 'is_taken': true} : json,
      ],
    ));
  }

  static void _removeById(List<Map<String, Object?>> bookings, String id) =>
      bookings.removeWhere((json) => json['id'] == id);

  @override
  Future<CancelOutcome> cancel(String bookingId) async {
    try {
      // Kept first and sent second, so the cancellation survives whatever
      // happens to the request.
      await _cancellations.add(bookingId);
      // For the customer it is cancelled from here on, sent or not.
      await _updateCopy((bookings) => _removeById(bookings, bookingId));
      // What this flush gave up is not told here. It can only be the
      // cancellation of another booking, on its last attempt; that
      // booking comes back with the next list.
      await _cancellations.flush();
      final waiting = await _cancellations.pendingBookingIds();
      if (!waiting.contains(bookingId)) return .confirmed;
      // Asked after the flush: the answer to this very cancellation may
      // have been the one that started the pause.
      return _pause.remaining != null
          ? .waitingForBackend
          : .waitingForConnection;
    } on Exception catch (error) {
      throw BookingException('Could not cancel the booking', cause: error);
    }
  }

  @override
  Future<UnsentCancellations> sendUnsentCancellations({
    bool retryNow = false,
  }) async {
    try {
      final gaveUp = await _cancellations.flush(retryNow: retryNow);
      final waiting = await _cancellations.pendingBookingIds();
      // Asked after the flush, as in [cancel]: one of these requests may
      // have got the busy answer, or the pause ran before and nothing was
      // sent at all.
      return UnsentCancellations(
        waiting.length,
        backendBusy: _pause.remaining != null,
        gaveUp: gaveUp,
      );
    } on Exception {
      // The store could not be read. Nothing can be said or sent now; the
      // next call tries again.
      return .none;
    }
  }

  @override
  Stream<int> watchUnsentCancellations() => _cancellations.pendingCount
      // The store could not be read. The next change tries again.
      .handleError((Object _) {}, test: (error) => error is Exception)
      .distinct();

  @override
  Future<Booking> reschedule(String bookingId, DateTime start) async {
    try {
      final json = await _ask(
        () => _dataSource.rescheduleBooking(bookingId, start),
      );
      final booking = _bookingFromJson(json);
      await _updateCopy((bookings) {
        _removeById(bookings, bookingId);
        bookings.add(json);
      });
      await _takeInCopy(booking);
      return booking;
    } on SlotConflict {
      throw const SlotUnavailableException();
    } on BookingMissing {
      throw const BookingNotFoundException();
    } on FormatException catch (error) {
      throw BookingException('Malformed booking response', cause: error);
    } on Exception catch (error) {
      throw BookingException('Could not move the booking', cause: error);
    }
  }

  static Booking _bookingFromJson(Map<String, Object?> json) {
    if (json case {
      'id': final String id,
      'service_id': final String serviceId,
      'start': final String start,
    }) {
      return Booking(
        id: id,
        serviceId: serviceId,
        start: DateTime.parse(start).toLocal(),
      );
    }
    throw FormatException('Unexpected booking payload', json);
  }

  static List<TimeSlot> _slotsFromJson(List<Map<String, Object?>> payload) => [
    for (final json in payload) _slotFromJson(json),
  ];

  /// A slot is two fields, so it is parsed here instead of through a DTO
  /// class. Start times are shown in the device's time zone, whichever zone
  /// the backend sends.
  static TimeSlot _slotFromJson(Map<String, Object?> json) {
    if (json case {'start': final String start}) {
      final isTaken = json['is_taken'];
      if (isTaken is bool?) {
        return TimeSlot(
          start: DateTime.parse(start).toLocal(),
          isTaken: isTaken ?? false,
        );
      }
    }
    throw FormatException('Unexpected slot payload', json);
  }
}
