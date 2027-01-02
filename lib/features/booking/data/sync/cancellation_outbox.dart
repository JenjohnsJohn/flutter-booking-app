import 'package:write_outbox/write_outbox.dart';

import '../datasources/booking_data_source.dart';
import 'backend_pause.dart';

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
    BackendPause? pause,
    DateTime Function() now = DateTime.now,
  }) : _now = now,
       _pause = pause ?? BackendPause(now: now) {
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
  ///
  /// Only a request that got an answer, or failed in a way nobody can
  /// name, is an attempt. One that did not reach the backend (see
  /// [BackendUnreachable]) is not counted, so a cancellation waits for as
  /// long as the phone is offline.
  static const int maxAttempts = 20;

  /// The shortest time between two flushes that skip the waiting times.
  ///
  /// An early attempt that fails counts towards [maxAttempts] like any
  /// other. Without this limit a customer who keeps switching between apps
  /// while the backend has a problem would use the attempts up within
  /// minutes, and the cancellation would be given up long before the
  /// backend is well again.
  static const Duration retryNowEvery = Duration(minutes: 1);

  /// The longest time a busy backend is left alone, whatever it asked for.
  static const Duration longestWait = BackendPause.longest;

  static const String _type = 'booking.cancel';
  static const String _bookingId = 'booking_id';

  final BookingDataSource _dataSource;
  late final Outbox _outbox;
  final DateTime Function() _now;
  DateTime? _lastRetryNow;

  /// On while the backend has asked to be left alone, see [BackendBusy].
  /// Shared with the repository, so a busy answer to any request holds the
  /// cancellations back too. Not kept over a restart: the waiting time of
  /// each cancellation is, in the store, and an ordinary flush goes by
  /// that.
  final BackendPause _pause;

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
  /// When a request does not reach the backend (see [BackendUnreachable])
  /// the flush ends there: the cancellations behind it are not tried, none
  /// of them loses an attempt or gets a waiting time, and the next flush
  /// starts with the same one.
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
  /// to be asked. Such a flush does not count as one with [retryNow]. It
  /// makes no difference which request got that answer, a cancellation or
  /// one of the repository's.
  ///
  /// When a cancellation gets that answer in this flush, the flush ends
  /// there as well: the ones behind it are not sent, lose no attempt and
  /// get no waiting time of their own.
  ///
  /// Returns the ids of the bookings whose cancellation was given up in
  /// this flush, after [maxAttempts] failed attempts. Their bookings were
  /// never cancelled at the backend and will be listed again, so this is
  /// the one moment the app can say why. Empty in nearly every flush. A
  /// cancellation that was sent is not in it, and neither is one that
  /// still waits.
  Future<Set<String>> flush({bool retryNow = false}) async {
    if (_pause.remaining != null) return const {};
    final report = await _outbox.flush(retryNow: retryNow && _mayRetryNow());
    return {
      for (final dropped in report.dropped)
        if (dropped.gaveUp)
          if (dropped.entry.payload[_bookingId] case final String id) id,
    };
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
    // A cancellation before this one got the busy answer in this very
    // flush. Nothing is sent and nothing is counted: the outbox leaves
    // this cancellation as it is and ends the flush, as it does for a
    // backend that cannot be reached.
    if (_pause.remaining != null) {
      return const SendResult.unreachable('The backend asked for a pause');
    }
    try {
      // An exception without a name of its own goes on to the outbox,
      // which counts it as a failed attempt and tries again later.
      await _dataSource.cancelBooking(bookingId);
    } on BackendUnreachable catch (unreachable) {
      // Not an attempt: the backend has not seen the request. The outbox
      // leaves the cancellation as it is and ends the flush.
      return SendResult.unreachable(unreachable.reason);
    } on BackendBusy catch (busy) {
      final wait = _pause.start(busy.retryAfter);
      // The outbox keeps the time with the cancellation, so it also holds
      // after a restart; the attempt counts like any other failed one.
      return SendResult.retryAfter(wait, 'The backend is busy');
    }
    return const SendResult.done();
  }
}
