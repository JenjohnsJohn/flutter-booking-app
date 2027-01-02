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
  late bool reachable;
  late Duration? busyFor;

  int requestsFor(String bookingId) =>
      verify(() => dataSource.cancelBooking(bookingId)).callCount;

  setUp(() {
    dataSource = _MockBookingDataSource();
    now = DateTime(2026, 12, 23, 9);
    online = false;
    reachable = true;
    busyFor = null;
    when(() => dataSource.cancelBooking(any())).thenAnswer((_) async {
      if (!reachable) throw const BackendUnreachable('no route to host');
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

    test('a busy answer ends the flush: the cancellation behind it is '
        'not sent into the pause', () async {
      await outbox.add('bkg-7');
      await outbox.add('bkg-8');
      busyFor = const Duration(seconds: 30);

      await outbox.flush();

      expect(requestsFor('bkg-7'), 1);
      verifyNever(() => dataSource.cancelBooking('bkg-8'));
      expect(await outbox.pendingBookingIds(), {'bkg-7', 'bkg-8'});
    });

    test('the cancellation behind a busy answer has lost no attempt and '
        'waits no longer than the pause', () async {
      await outbox.add('bkg-7');
      await outbox.add('bkg-8');
      busyFor = const Duration(seconds: 30);
      await outbox.flush();
      expect(requestsFor('bkg-7'), 1);
      busyFor = null;
      online = true;

      // Not yet.
      now = now.add(const Duration(seconds: 29));
      await outbox.flush();
      verifyNever(() => dataSource.cancelBooking(any()));

      now = now.add(const Duration(seconds: 1));
      await outbox.flush();

      expect(requestsFor('bkg-7'), 1);
      expect(requestsFor('bkg-8'), 1);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('the cancellation behind a busy answer is not given up with the '
        'one that got it', () async {
      await outbox.add('bkg-7');
      await outbox.flush();
      expect(requestsFor('bkg-7'), 1);
      // The backend is busy from the second attempt on; bkg-8 is made
      // then and stands behind bkg-7 in every flush.
      busyFor = const Duration(seconds: 1);
      await outbox.add('bkg-8');
      final gaveUp = <String>{};
      for (var i = 1; i < CancellationOutbox.maxAttempts; i++) {
        now = now.add(const Duration(hours: 1));
        gaveUp.addAll(await outbox.flush());
      }

      expect(gaveUp, {'bkg-7'});
      expect(await outbox.pendingBookingIds(), {'bkg-8'});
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

  group('a backend that cannot be reached', () {
    setUp(() => reachable = false);

    test('keeps the cancellation however often it is tried: a request '
        'that did not arrive is not an attempt', () async {
      await outbox.add('bkg-7');
      for (var i = 0; i < CancellationOutbox.maxAttempts * 3; i++) {
        await outbox.flush();
        now = now.add(const Duration(hours: 1));
      }

      expect(requestsFor('bkg-7'), CancellationOutbox.maxAttempts * 3);
      expect(await outbox.pendingBookingIds(), {'bkg-7'});
    });

    test('gives it no waiting time: the next flush asks again', () async {
      await outbox.add('bkg-7');
      await outbox.flush();
      expect(requestsFor('bkg-7'), 1);

      await outbox.flush();

      expect(requestsFor('bkg-7'), 1);
    });

    test('is sent with the first flush after the backend is back', () async {
      await outbox.add('bkg-7');
      await outbox.flush();
      reachable = true;
      online = true;

      await outbox.flush();

      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('ends the flush: the cancellations behind it are not tried', () async {
      await outbox.add('bkg-7');
      await outbox.add('bkg-8');

      await outbox.flush();

      expect(requestsFor('bkg-7'), 1);
      verifyNever(() => dataSource.cancelBooking('bkg-8'));
      expect(await outbox.pendingBookingIds(), {'bkg-7', 'bkg-8'});
    });

    test('does not tell the number of waiting cancellations again', () async {
      final counts = <int>[];
      final listening = outbox.pendingCount.listen(counts.add);
      addTearDown(listening.cancel);
      await outbox.add('bkg-7');
      await pumpEventQueue();
      expect(counts, [1]);

      await outbox.flush();
      await pumpEventQueue();

      expect(counts, [1]);
    });

    test(
      'does not start a pause: that is for a backend that answered',
      () async {
        final pause = BackendPause(now: () => now);
        outbox = CancellationOutbox(
          dataSource,
          store: InMemoryOutboxStore(),
          pause: pause,
          now: () => now,
        );
        await outbox.add('bkg-7');

        await outbox.flush();

        expect(pause.remaining, isNull);
      },
    );

    test('leaves the attempts that failed before as they were', () async {
      // Five requests that failed in a way nobody can name.
      reachable = true;
      await outbox.add('bkg-7');
      for (var i = 0; i < 5; i++) {
        await outbox.flush();
        now = now.add(const Duration(hours: 1));
      }
      expect(requestsFor('bkg-7'), 5);

      // A day without a connection in between.
      reachable = false;
      for (var i = 0; i < 24; i++) {
        await outbox.flush();
        now = now.add(const Duration(hours: 1));
      }
      expect(requestsFor('bkg-7'), 24);
      expect(await outbox.pendingBookingIds(), {'bkg-7'});

      // Given up after the fifteen attempts that were left, not earlier
      // and not later.
      reachable = true;
      for (var i = 0; i < CancellationOutbox.maxAttempts - 6; i++) {
        await outbox.flush();
        now = now.add(const Duration(hours: 1));
      }
      expect(await outbox.pendingBookingIds(), {'bkg-7'});
      await outbox.flush();

      expect(requestsFor('bkg-7'), CancellationOutbox.maxAttempts - 5);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('leaves a waiting time from an earlier failure as it was', () async {
      reachable = true;
      await cancelWithoutConnection('bkg-7');
      reachable = false;

      // Coming back to the app skips the waiting time; the request does
      // not arrive.
      await outbox.flush(retryNow: true);
      expect(requestsFor('bkg-7'), 1);

      // The waiting time of the failure before still runs.
      reachable = true;
      online = true;
      await outbox.flush();
      verifyNever(() => dataSource.cancelBooking('bkg-7'));

      now = now.add(const Duration(hours: 1));
      await outbox.flush();
      expect(await outbox.pendingBookingIds(), isEmpty);
    });
  });

  group('flush answers with the bookings whose cancellation it gave up:', () {
    /// Fails all attempts but the last one, an hour apart.
    Future<void> failAllButTheLastAttempt(String bookingId) async {
      await outbox.add(bookingId);
      for (var i = 1; i < CancellationOutbox.maxAttempts; i++) {
        expect(await outbox.flush(), isEmpty);
        now = now.add(const Duration(hours: 1));
      }
      expect(await outbox.pendingBookingIds(), contains(bookingId));
    }

    test('none when the cancellation was sent', () async {
      online = true;
      await outbox.add('bkg-7');

      expect(await outbox.flush(), isEmpty);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('none while it still waits, and the booking with the attempt '
        'that was the last', () async {
      await failAllButTheLastAttempt('bkg-7');

      expect(await outbox.flush(), {'bkg-7'});
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('once: the flush after it has nothing to say', () async {
      await failAllButTheLastAttempt('bkg-7');
      await outbox.flush();
      now = now.add(const Duration(hours: 1));

      expect(await outbox.flush(), isEmpty);
      expect(await outbox.flush(retryNow: true), isEmpty);
    });

    test('none when the last attempt went through', () async {
      await failAllButTheLastAttempt('bkg-7');
      online = true;

      expect(await outbox.flush(), isEmpty);
      expect(await outbox.pendingBookingIds(), isEmpty);
    });

    test('only the one that ran out of attempts, not the one that was '
        'sent in the same flush or the one that waits on', () async {
      await failAllButTheLastAttempt('bkg-7');
      when(() => dataSource.cancelBooking('bkg-8')).thenAnswer((_) async {});
      await outbox.add('bkg-8');
      await outbox.add('bkg-9');

      expect(await outbox.flush(), {'bkg-7'});
      expect(requestsFor('bkg-8'), 1);
      expect(await outbox.pendingBookingIds(), {'bkg-9'});
    });

    test('two in one flush', () async {
      await outbox.add('bkg-8');
      await failAllButTheLastAttempt('bkg-7');

      expect(await outbox.flush(), {'bkg-7', 'bkg-8'});
    });

    test('also when the last answer was a busy backend', () async {
      await failAllButTheLastAttempt('bkg-7');
      busyFor = const Duration(seconds: 1);

      expect(await outbox.flush(), {'bkg-7'});
    });

    test('never for a backend that cannot be reached', () async {
      await failAllButTheLastAttempt('bkg-7');
      reachable = false;

      for (var i = 0; i < 3; i++) {
        expect(await outbox.flush(), isEmpty);
        now = now.add(const Duration(hours: 1));
      }
      expect(await outbox.pendingBookingIds(), {'bkg-7'});
    });

    test('none while the backend is left alone: nothing is sent, and the '
        'last attempt is still to come', () async {
      final pause = BackendPause(now: () => now);
      outbox = CancellationOutbox(
        dataSource,
        store: InMemoryOutboxStore(),
        pause: pause,
        now: () => now,
      );
      await failAllButTheLastAttempt('bkg-7');
      clearInteractions(dataSource);
      // Another request got the busy answer.
      pause.start(const Duration(minutes: 5));

      expect(await outbox.flush(), isEmpty);
      expect(await outbox.flush(retryNow: true), isEmpty);
      verifyNever(() => dataSource.cancelBooking(any()));

      now = now.add(const Duration(minutes: 5));
      expect(await outbox.flush(), {'bkg-7'});
    });
  });

  test('an exception without a name is a failed attempt: the cancellation '
      'is given up after the usual number', () async {
    await outbox.add('bkg-7');
    for (var i = 0; i < CancellationOutbox.maxAttempts; i++) {
      await outbox.flush();
      now = now.add(const Duration(hours: 1));
    }

    expect(requestsFor('bkg-7'), CancellationOutbox.maxAttempts);
    expect(await outbox.pendingBookingIds(), isEmpty);
  });
}
