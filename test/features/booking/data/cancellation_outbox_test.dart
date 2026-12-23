import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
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

  int requestsFor(String bookingId) =>
      verify(() => dataSource.cancelBooking(bookingId)).callCount;

  setUp(() {
    dataSource = _MockBookingDataSource();
    now = DateTime(2026, 12, 23, 9);
    online = false;
    when(() => dataSource.cancelBooking(any())).thenAnswer((_) async {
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
}
