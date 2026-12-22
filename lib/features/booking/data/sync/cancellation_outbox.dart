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
  }) : _outbox = Outbox(
         store: store,
         send: (entry) => _send(dataSource, entry),
         maxAttempts: maxAttempts,
         now: now,
       );

  /// After this many failed attempts a cancellation is given up and the
  /// booking is listed again: better visible and cancellable once more than
  /// hidden for good while the business still expects the customer.
  static const int maxAttempts = 20;

  static const String _type = 'booking.cancel';
  static const String _bookingId = 'booking_id';

  final Outbox _outbox;

  /// Keeps the cancellation of the booking with [bookingId] for delivery.
  Future<void> add(String bookingId) => _outbox.add(
    _type,
    {_bookingId: bookingId},
    id: 'cancel:$bookingId',
    lane: 'booking:$bookingId',
  );

  /// Tries to deliver what is due. A failed attempt waits for its next
  /// turn; nothing is thrown for it.
  Future<void> flush() => _outbox.flush();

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
