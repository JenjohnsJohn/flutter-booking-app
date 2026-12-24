import 'package:write_outbox/write_outbox.dart';

import '../datasources/booking_data_source.dart';

/// Cancellations that the backend has not confirmed yet.
///
/// A cancellation is the one booking request that is safe to queue: the
/// backend accepts it again for a booking that is already gone, so sending
/// it twice does no harm, and no other customer can get in its way. Making
/// or moving a booking can be refused (the time was taken meanwhile), so
/// those still need a connection.
///
/// One entry per booking, with the booking id in the entry id: cancelling
/// the same booking twice does not queue a second request.
class CancellationOutbox {
  CancellationOutbox(
    this._dataSource, {
    required OutboxStore store,
    DateTime Function() now = DateTime.now,
  }) : _now = now {
    _outbox = Outbox(
      store: store,
      send: _send,
      maxAttempts: maxAttempts,
      now: now,
    );
  }

  /// After this many failed attempts a cancellation is given up and the
  /// booking is listed again: better visible and cancellable once more than
  /// hidden for good while the business still expects the customer.
  static const int maxAttempts = 20;

  /// The shortest time between two flushes that skip the waiting times.
  ///
  /// Every attempt counts towards [maxAttempts], an early one too. Without
  /// this limit a customer who keeps switching between apps while there is
  /// no connection would use the attempts up within minutes, and the
  /// cancellation would be given up long before the connection is back.
  static const Duration retryNowEvery = Duration(minutes: 1);

  /// The longest time a busy backend is left alone, whatever it asked for.
  ///
  /// The business keeps the time free for the customer until the
  /// cancellation arrives, so a backend that says "come back tomorrow" is
  /// asked again after this time all the same.
  static const Duration longestWait = Duration(minutes: 15);

  static const String _type = 'booking.cancel';
  static const String _bookingId = 'booking_id';

  final BookingDataSource _dataSource;
  late final Outbox _outbox;
  final DateTime Function() _now;
  DateTime? _lastRetryNow;

  /// Set while the backend has asked to be left alone, see [BackendBusy].
  /// Not kept over a restart: the waiting time of each cancellation is, in
  /// the store, and an ordinary flush goes by that.
  DateTime? _busyUntil;

  /// Keeps the cancellation of the booking with [bookingId] for delivery.
  Future<void> add(String bookingId) => _outbox.add(
    _type,
    {_bookingId: bookingId},
    id: 'cancel:$bookingId',
    lane: 'booking:$bookingId',
  );

  /// Tries to deliver what is due. A failed attempt waits for its next
  /// turn; nothing is thrown for it.
  ///
  /// With [retryNow] the cancellations whose waiting time after a failed
  /// attempt is not over are tried as well. For the moment there is a
  /// reason to think a request gets through now, such as the customer
  /// coming back to the app. Not more often than every [retryNowEvery]: in
  /// between, a flush with [retryNow] is an ordinary one.
  ///
  /// Sends nothing at all while the backend has asked to be left alone
  /// (see [BackendBusy]), with [retryNow] or without: the customer coming
  /// back to the app is no reason to ask a backend earlier than it wants
  /// to be asked. Such a flush does not count as one with [retryNow].
  Future<void> flush({bool retryNow = false}) async {
    if (_isLeftAlone()) return;
    await _outbox.flush(retryNow: retryNow && _mayRetryNow());
  }

  bool _isLeftAlone() {
    final until = _busyUntil;
    if (until == null) return false;
    final now = _now();
    // Further away than the longest wait: the clock was set back. It must
    // not keep the cancellations here for longer than the backend asked.
    if (now.isBefore(until) && until.difference(now) <= longestWait) {
      return true;
    }
    _busyUntil = null;
    return false;
  }

  bool _mayRetryNow() {
    final now = _now();
    final last = _lastRetryNow;
    // A clock that was set back must not lock early attempts out.
    if (last != null &&
        !now.isBefore(last) &&
        now.difference(last) < retryNowEvery) {
      return false;
    }
    _lastRetryNow = now;
    return true;
  }

  /// How many cancellations are waiting, told again every time the outbox
  /// changed: one was kept, sent or given up, or an attempt failed.
  ///
  /// Starts with the next change. Whoever needs the number right now asks
  /// [pendingBookingIds].
  Stream<int> get pendingCount =>
      _outbox.changes.asyncMap((_) async => (await _outbox.pending()).length);

  /// Ids of the bookings whose cancellation is still waiting.
  Future<Set<String>> pendingBookingIds() async => {
    for (final entry in await _outbox.pending())
      if (entry.payload[_bookingId] case final String id) id,
  };

  Future<SendResult> _send(OutboxEntry entry) async {
    final bookingId = entry.payload[_bookingId];
    if (bookingId is! String) {
      return const SendResult.discard('No booking id in the entry');
    }
    try {
      // Throws when the backend cannot be reached; the outbox counts that
      // as a failed attempt and tries again later.
      await _dataSource.cancelBooking(bookingId);
    } on BackendBusy catch (busy) {
      final wait = busy.retryAfter > longestWait
          ? longestWait
          : busy.retryAfter;
      _busyUntil = _now().add(wait);
      // The outbox keeps the time with the cancellation, so it also holds
      // after a restart; the attempt counts like any other failed one.
      return SendResult.retryAfter(wait, 'The backend is busy');
    }
    return const SendResult.done();
  }
}
