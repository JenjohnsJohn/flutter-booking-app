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
    BookingDataSource dataSource, {
    required OutboxStore store,
    DateTime Function() now = DateTime.now,
  }) : _now = now,
       _outbox = Outbox(
         store: store,
         send: (entry) => _send(dataSource, entry),
         maxAttempts: maxAttempts,
         now: now,
       );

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

  static const String _type = 'booking.cancel';
  static const String _bookingId = 'booking_id';

  final Outbox _outbox;
  final DateTime Function() _now;
  DateTime? _lastRetryNow;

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
  Future<void> flush({bool retryNow = false}) =>
      _outbox.flush(retryNow: retryNow && _mayRetryNow());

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

  static Future<SendResult> _send(
    BookingDataSource dataSource,
    OutboxEntry entry,
  ) async {
    final bookingId = entry.payload[_bookingId];
    if (bookingId is! String) {
      return const SendResult.discard('No booking id in the entry');
    }
    // Throws when the backend cannot be reached; the outbox counts that as
    // a failed attempt and tries again later.
    await dataSource.cancelBooking(bookingId);
    return const SendResult.done();
  }
}
