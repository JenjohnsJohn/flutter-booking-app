import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
import 'package:booking_app/features/booking/data/sync/backend_pause.dart';
import 'package:booking_app/features/booking/data/sync/cancellation_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:write_outbox/write_outbox.dart';

class _MockBookingDataSource extends Mock implements BookingDataSource {}

void main() {
  late _MockBookingDataSource dataSource;
  late CancellationOutbox outbox;
  late DateTime now;
  late bool online;
  late Duration? busyFor;

  int requestsFor(String bookingId) =>
      verify(() => dataSource.cancelBooking(bookingId)).callCount;

  setUp(() {
    dataSource = _MockBookingDataSource();
    now = DateTime(2026, 12, 23, 9);
    online = false;
    busyFor = null;
    when(() => dataSource.cancelBooking(any())).thenAnswer((_) async {
      if (busyFor case final wait?) throw BackendBusy(wait);
      if (!online) throw Exception('offline');
    });
    outbox = CancellationOutbox(
      dataSource,
      store: InMemoryOutboxStore(),
      now: () => now,
    );
  });

  /// Keeps a cancellation and tries it once without a connection, so it
  /// waits for its next turn (about two seconds after the first failure).
  Future<void> cancelWithoutConnection(String bookingId) async {
    await outbox.add(bookingId);
    await outbox.flush();
    expect(requestsFor(bookingId), 1);
  }

  group('flush', () {
    test(
      'leaves a cancellation alone whose waiting time is not over',
      () async {
        await cancelWithoutConnection('bkg-7');
        online = true;

        await outbox.flush();

        verifyNever(() => dataSource.cancelBooking('bkg-7'));
        expect(await outbox.pendingBookingIds(), {'bkg-7'});
      },
    );

    test(
      'with retryNow sends it although its waiting time is not over',
      () async {
        await cancelWithoutConnection('bkg-7');
        online = true;

        await outbox.flush(retryNow: true);

        expect(requestsFor('bkg-7'), 1);
        expect(await outbox.pendingBookingIds(), isEmpty);
      },
    );

    test('with retryNow a second time within a minute is an ordinary flush, '
        'so early attempts cannot use up the attempts', () async {
      await cancelWithoutConnection('bkg-7');

      // Still no connection: the early attempt fails and counts.
      await outbox.flush(retryNow: true);
      expect(requestsFor('bkg-7'), 1);

      // A second later the customer is back again. The wait after two
      // failures is at least three seconds, so nothing is due.
      now = now.add(const Duration(seconds: 1));
      await outbox.flush(retryNow: true);

      verifyNever(() => dataSource.cancelBooking('bkg-7'));
      expect(await outbox.pendingBookingIds(), {'bkg-7'});
    });

    test('with retryNow skips the waiting time again after a minute', () async {
      await cancelWithoutConnection('bkg-7');
      await outbox.flush(retryNow: true);
      expect(requestsFor('bkg-7'), 1);

      // A minute later another booking is cancelled without a connection,
      // which also tries the first one again: it was due.
      now = now.add(CancellationOutbox.retryNowEvery);
      await cancelWithoutConnection('bkg-8');
      expect(requestsFor('bkg-7'), 1);

      online = true;
      await outbox.flush(retryNow: true);

      expect(requestsFor('bkg-7'), 1);
      expect(requestsFor('bkg-8'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test(
      'with retryNow is not locked out by a clock that was set back',
      () async {
        await cancelWithoutConnection('bkg-7');
        await outbox.flush(retryNow: true);
        expect(requestsFor('bkg-7'), 1);

        now = now.subtract(const Duration(hours: 1));
        online = true;
        await outbox.flush(retryNow: true);

        expect(requestsFor('bkg-7'), 1);
        expect(await outbox.pendingBookingIds(), isEmpty);
      },
    );

    test('an ordinary flush does not start the minute', () async {
      await cancelWithoutConnection('bkg-7');
      online = true;

      await outbox.flush();
      await outbox.flush(retryNow: true);

      expect(requestsFor('bkg-7'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });
  });

  group('a backend that asks to be left alone', () {
    /// Keeps a cancellation and tries it once; the backend answers that it
    /// is busy for [wait].
    Future<void> cancelAtBusyBackend(String bookingId, Duration wait) async {
      busyFor = wait;
      await outbox.add(bookingId);
      await outbox.flush();
      expect(requestsFor(bookingId), 1);
      busyFor = null;
      online = true;
    }

    test('keeps the cancellation', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));

      expect(await outbox.pendingBookingIds(), {'bkg-7'});
    });

    test('is not asked again before that time is over, although the usual '
        'wait after one failure is', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));

      now = now.add(const Duration(seconds: 29));
      await outbox.flush();

      verifyNever(() => dataSource.cancelBooking('bkg-7'));
      expect(await outbox.pendingBookingIds(), {'bkg-7'});
    });

    test('is asked again when that time is over', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));

      now = now.add(const Duration(seconds: 30));
      await outbox.flush();

      expect(requestsFor('bkg-7'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('is not asked earlier by an ordinary flush after a restart: the '
        'time is kept with the cancellation', () async {
      final store = InMemoryOutboxStore();
      outbox = CancellationOutbox(dataSource, store: store, now: () => now);
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));

      final afterRestart = CancellationOutbox(
        dataSource,
        store: store,
        now: () => now,
      );
      now = now.add(const Duration(seconds: 29));
      await afterRestart.flush();
      verifyNever(() => dataSource.cancelBooking('bkg-7'));

      now = now.add(const Duration(seconds: 1));
      await afterRestart.flush();

      expect(requestsFor('bkg-7'), 1);
      expect(await afterRestart.pendingBookingIds(), isEmpty);
    });

    test('is not asked earlier with retryNow either', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));

      now = now.add(const Duration(seconds: 29));
      await outbox.flush(retryNow: true);

      verifyNever(() => dataSource.cancelBooking('bkg-7'));
      expect(await outbox.pendingBookingIds(), {'bkg-7'});
    });

    test('a flush with retryNow that sent nothing does not start the '
        'minute', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));
      await outbox.flush(retryNow: true);
      verifyNever(() => dataSource.cancelBooking('bkg-7'));

      // The time is over and the backend is gone: an ordinary failure,
      // after which the cancellation waits for its next turn.
      now = now.add(const Duration(seconds: 30));
      online = false;
      await outbox.flush();
      expect(requestsFor('bkg-7'), 1);

      // A second later the customer is back, well within a minute of the
      // flush that sent nothing. No early attempt was made so far, so this
      // one is allowed.
      now = now.add(const Duration(seconds: 1));
      online = true;
      await outbox.flush(retryNow: true);

      expect(requestsFor('bkg-7'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('another cancellation made meanwhile is kept and not sent', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));

      await outbox.add('bkg-8');
      await outbox.flush();

      verifyNever(() => dataSource.cancelBooking(any()));
      expect(await outbox.pendingBookingIds(), {'bkg-7', 'bkg-8'});

      now = now.add(const Duration(seconds: 30));
      await outbox.flush();

      expect(requestsFor('bkg-7'), 1);
      expect(requestsFor('bkg-8'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('is asked again after the longest wait when it asked for '
        'more', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(days: 1));

      now = now.add(
        CancellationOutbox.longestWait - const Duration(seconds: 1),
      );
      await outbox.flush();
      verifyNever(() => dataSource.cancelBooking('bkg-7'));

      now = now.add(const Duration(seconds: 1));
      await outbox.flush();

      expect(requestsFor('bkg-7'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('a wait of zero is an ordinary failure', () async {
      await cancelAtBusyBackend('bkg-7', Duration.zero);

      await outbox.flush(retryNow: true);

      expect(requestsFor('bkg-7'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('a clock that was set back does not keep the cancellation '
        'here', () async {
      await cancelAtBusyBackend('bkg-7', const Duration(seconds: 30));

      now = now.subtract(const Duration(hours: 1));
      await outbox.flush(retryNow: true);

      expect(requestsFor('bkg-7'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('a pause that another request started holds the cancellations '
        'back as well', () async {
      final pause = BackendPause(now: () => now);
      outbox = CancellationOutbox(
        dataSource,
        store: InMemoryOutboxStore(),
        pause: pause,
        now: () => now,
      );
      online = true;
      pause.start(const Duration(seconds: 30));

      await outbox.add('bkg-7');
      await outbox.flush(retryNow: true);
      verifyNever(() => dataSource.cancelBooking(any()));
      expect(await outbox.pendingBookingIds(), {'bkg-7'});

      now = now.add(const Duration(seconds: 30));
      await outbox.flush();
      expect(requestsFor('bkg-7'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('a busy answer to a cancellation starts the pause it was given, '
        'for the time that is kept with the cancellation', () async {
      final pause = BackendPause(now: () => now);
      outbox = CancellationOutbox(
        dataSource,
        store: InMemoryOutboxStore(),
        pause: pause,
        now: () => now,
      );
      expect(pause.remaining, isNull);

      await cancelAtBusyBackend('bkg-7', const Duration(days: 1));

      expect(pause.remaining, BackendPause.longest);
    });

    test('counts as a failed attempt: the cancellation is given up after '
        'the usual number', () async {
      busyFor = const Duration(seconds: 1);
      await outbox.add('bkg-7');
      for (var i = 0; i < CancellationOutbox.maxAttempts; i++) {
        await outbox.flush();
        now = now.add(const Duration(hours: 1));
      }

      expect(requestsFor('bkg-7'), CancellationOutbox.maxAttempts);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });
  });
}
