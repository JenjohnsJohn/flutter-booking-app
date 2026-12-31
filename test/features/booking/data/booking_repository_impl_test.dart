import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
import 'package:booking_app/features/booking/data/local/bookings_cache.dart';
import 'package:booking_app/features/booking/data/local/slots_cache.dart';
import 'package:booking_app/features/booking/data/repositories/booking_repository_impl.dart';
import 'package:booking_app/features/booking/data/sync/backend_pause.dart';
import 'package:booking_app/features/booking/data/sync/cancellation_outbox.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/slots_snapshot.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/entities/unsent_cancellations.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:write_outbox/write_outbox.dart';

class _MockBookingDataSource extends Mock implements BookingDataSource {}

/// A store that cannot save, as when the disk is full.
class _BrokenStore implements OutboxStore {
  @override
  Future<List<OutboxEntry>> loadAll() async => const [];

  @override
  Future<void> put(OutboxEntry entry) => throw const FormatException('full');

  @override
  Future<void> remove(String id) async {}
}

/// A store whose list cannot be read any more once [readable] is false,
/// as when the file was damaged while the app was running.
class _UnreadableAfterPut implements OutboxStore {
  final _entries = InMemoryOutboxStore();
  bool readable = true;

  @override
  Future<List<OutboxEntry>> loadAll() => readable
      ? _entries.loadAll()
      : Future.error(const FormatException('damaged'));

  @override
  Future<void> put(OutboxEntry entry) => _entries.put(entry);

  @override
  Future<void> remove(String id) => _entries.remove(id);
}

BookingRepositoryImpl _repositoryOn(
  BookingDataSource dataSource, {
  OutboxStore? store,
  BookingsCache? cache,
  SlotsCache? slotsCache,
  DateTime Function() now = DateTime.now,
}) {
  // One pause for both, as the service locator wires it.
  final pause = BackendPause(now: now);
  return BookingRepositoryImpl(
    dataSource,
    CancellationOutbox(
      dataSource,
      store: store ?? InMemoryOutboxStore(),
      pause: pause,
      now: now,
    ),
    cache ?? InMemoryBookingsCache(),
    slotsCache ?? InMemorySlotsCache(),
    pause,
    now: now,
  );
}

final _from = DateTime(2026, 12, 8, 9, 15);
final _to = DateTime(2026, 12, 15, 9, 15);

void main() {
  late _MockBookingDataSource dataSource;
  late BookingRepositoryImpl repository;

  setUp(() {
    dataSource = _MockBookingDataSource();
    repository = _repositoryOn(dataSource);
  });

  void givenPayload(List<Map<String, Object?>> payload) {
    when(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
        .thenAnswer((_) async => payload);
  }

  Future<List<TimeSlot>> getSlots() async =>
      (await repository.getSlots('svc-1', from: _from, to: _to)).slots;

  test('maps the payload to time slots', () async {
    givenPayload([
      {'start': '2026-12-08T10:00:00', 'is_taken': true},
    ]);

    expect(await getSlots(), [
      TimeSlot(start: DateTime(2026, 12, 8, 10), isTaken: true),
    ]);
  });

  test('treats a slot without is_taken as free', () async {
    givenPayload([
      {'start': '2026-12-08T10:00:00'},
    ]);

    expect((await getSlots()).single.isTaken, isFalse);
  });

  test('converts a UTC start to the same instant in local time', () async {
    givenPayload([
      {'start': '2026-12-08T10:00:00Z'},
    ]);

    final start = (await getSlots()).single.start;

    expect(start.isUtc, isFalse);
    expect(start.isAtSameMomentAs(DateTime.utc(2026, 12, 8, 10)), isTrue);
  });

  test('reports a malformed payload as a BookingException', () {
    givenPayload([
      {'start': 'tomorrow morning'},
    ]);

    expect(
      getSlots(),
      throwsA(
        isA<BookingException>().having(
          (e) => e.cause,
          'cause',
          isA<FormatException>(),
        ),
      ),
    );
  });

  test('reports a wrongly typed field as a BookingException', () {
    givenPayload([
      {'start': '2026-12-08T10:00:00', 'is_taken': 'no'},
    ]);

    expect(getSlots(), throwsA(isA<BookingException>()));
  });

  test('reports a data source failure as a BookingException', () {
    when(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
        .thenThrow(Exception('offline'));

    expect(getSlots(), throwsA(isA<BookingException>()));
  });

  group('booking a time', () {
    final start = DateTime(2026, 12, 8, 10);

    void givenResponse(Map<String, Object?> response) {
      when(() => dataSource.createBooking('svc-1', start))
          .thenAnswer((_) async => response);
    }

    test('maps the response to a booking in local time', () async {
      givenResponse({
        'id': 'bkg-7',
        'service_id': 'svc-1',
        'start': start.toUtc().toIso8601String(),
      });

      final booking = await repository.book('svc-1', start);

      expect(booking, Booking(id: 'bkg-7', serviceId: 'svc-1', start: start));
      expect(booking.start.isUtc, isFalse);
    });

    test('reports a conflict as a time that is no longer available', () {
      when(() => dataSource.createBooking('svc-1', start))
          .thenThrow(const SlotConflict());

      expect(
        repository.book('svc-1', start),
        throwsA(isA<SlotUnavailableException>()),
      );
    });

    test('reports a malformed response as a BookingException', () {
      givenResponse({'id': 7, 'service_id': 'svc-1', 'start': 'soon'});

      expect(
        repository.book('svc-1', start),
        throwsA(
          isA<BookingException>()
              .having((e) => e, 'type', isNot(isA<SlotUnavailableException>()))
              .having((e) => e.cause, 'cause', isA<FormatException>()),
        ),
      );
    });

    test('reports a data source failure as a BookingException', () {
      when(() => dataSource.createBooking('svc-1', start))
          .thenThrow(Exception('offline'));

      expect(
        repository.book('svc-1', start),
        throwsA(
          isA<BookingException>().having(
            (e) => e,
            'type',
            isNot(isA<SlotUnavailableException>()),
          ),
        ),
      );
    });
  });

  group('the customer\'s bookings', () {
    test('maps the payload to bookings in local time', () async {
      when(dataSource.fetchBookings).thenAnswer(
        (_) async => [
          {
            'id': 'bkg-7',
            'service_id': 'svc-1',
            'start': '2026-12-08T10:00:00Z',
          },
        ],
      );

      final booking = (await repository.getBookings()).bookings.single;

      expect(booking.id, 'bkg-7');
      expect(booking.serviceId, 'svc-1');
      expect(booking.start.isUtc, isFalse);
      expect(
        booking.start.isAtSameMomentAs(DateTime.utc(2026, 12, 8, 10)),
        isTrue,
      );
    });

    test('reports a malformed payload as a BookingException', () {
      when(dataSource.fetchBookings).thenAnswer(
        (_) async => [
          {'id': 'bkg-7', 'start': '2026-12-08T10:00:00Z'},
        ],
      );

      expect(
        repository.getBookings(),
        throwsA(
          isA<BookingException>().having(
            (e) => e.cause,
            'cause',
            isA<FormatException>(),
          ),
        ),
      );
    });

    test('reports a data source failure as a BookingException', () {
      when(dataSource.fetchBookings).thenThrow(Exception('offline'));

      expect(repository.getBookings(), throwsA(isA<BookingException>()));
    });
  });

  group('cancelling a booking', () {
    Map<String, Object?> payload(String id) => {
      'id': id,
      'service_id': 'svc-1',
      'start': '2026-12-08T10:00:00Z',
    };

    setUp(() {
      when(dataSource.fetchBookings)
          .thenAnswer((_) async => [payload('bkg-7'), payload('bkg-8')]);
    });

    Future<List<String>> listedIds() async => [
      for (final booking in (await repository.getBookings()).bookings)
        booking.id,
    ];

    test('is confirmed when the data source took it', () async {
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {});

      expect(await repository.cancel('bkg-7'), CancelOutcome.confirmed);

      verify(() => dataSource.cancelBooking('bkg-7')).called(1);
      expect((await repository.sendUnsentCancellations()).count, 0);
    });

    test('waits for a connection when the data source cannot be reached, '
        'and the booking is not listed any more', () async {
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(Exception('offline'));

      expect(
        await repository.cancel('bkg-7'),
        CancelOutcome.waitingForConnection,
      );

      // The backend still has the booking; the customer no longer sees it.
      expect(await listedIds(), ['bkg-8']);
    });

    test('waits when the request does not reach the backend, and is sent '
        'with the next try, without a waiting time', () async {
      var reachable = false;
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {
        if (!reachable) throw const BackendUnreachable();
      });

      expect(
        await repository.cancel('bkg-7'),
        CancelOutcome.waitingForConnection,
      );
      expect(await listedIds(), ['bkg-8']);
      expect((await repository.sendUnsentCancellations()).count, 1);

      reachable = true;

      // An ordinary flush a moment later: nothing to wait for.
      expect((await repository.sendUnsentCancellations()).count, 0);
      verify(() => dataSource.cancelBooking('bkg-7')).called(3);
    });

    test('waits as well when the backend is busy, and is sent when the '
        'time it asked for is over', () async {
      var now = DateTime(2026, 12, 7, 9);
      repository = _repositoryOn(dataSource, now: () => now);
      var busy = true;
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {
        if (busy) throw const BackendBusy(Duration(minutes: 2));
      });
      // The list was on screen when the customer cancelled.
      expect(await listedIds(), ['bkg-7', 'bkg-8']);

      // Not "waiting for a connection": the backend answered.
      expect(await repository.cancel('bkg-7'), CancelOutcome.waitingForBackend);
      // From the copy now: the backend has asked for two minutes.
      expect(await listedIds(), ['bkg-8']);

      // Back in the app a minute later: too early for this backend.
      busy = false;
      now = now.add(const Duration(minutes: 1));
      expect(
        (await repository.sendUnsentCancellations(retryNow: true)).count,
        1,
      );
      verify(() => dataSource.cancelBooking('bkg-7')).called(1);

      now = now.add(const Duration(minutes: 1));
      expect((await repository.sendUnsentCancellations()).count, 0);
      verify(() => dataSource.cancelBooking('bkg-7')).called(1);
    });

    test('says which of the two it waits for: a busy backend only while '
        'the time it asked for runs', () async {
      var now = DateTime(2026, 12, 7, 9);
      repository = _repositoryOn(dataSource, now: () => now);
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(const BackendBusy(Duration(minutes: 2)));
      when(() => dataSource.cancelBooking('bkg-8'))
          .thenThrow(const BackendUnreachable());

      expect(await repository.cancel('bkg-7'), CancelOutcome.waitingForBackend);
      // One second before the two minutes are over.
      now = now.add(const Duration(minutes: 1, seconds: 59));
      expect(await repository.cancel('bkg-8'), CancelOutcome.waitingForBackend);
      verifyNever(() => dataSource.cancelBooking('bkg-8'));

      // The time is over, and the phone has lost its connection.
      now = now.add(const Duration(seconds: 1));
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(const BackendUnreachable());
      expect(
        await repository.cancel('bkg-8'),
        CancelOutcome.waitingForConnection,
      );
    });

    group('sending the waiting ones says what they wait for:', () {
      late DateTime now;

      setUp(() {
        now = DateTime(2026, 12, 7, 9);
        repository = _repositoryOn(dataSource, now: () => now);
      });

      test('a connection, when the request does not arrive', () async {
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendUnreachable());
        await repository.cancel('bkg-7');

        expect(
          await repository.sendUnsentCancellations(retryNow: true),
          const UnsentCancellations(1),
        );
      });

      test('the backend, when this attempt got the busy answer', () async {
        // Offline when the customer cancelled ...
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendUnreachable());
        expect(
          await repository.cancel('bkg-7'),
          CancelOutcome.waitingForConnection,
        );

        // ... and online again, with a backend that has no time.
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendBusy(Duration(minutes: 2)));
        expect(
          await repository.sendUnsentCancellations(retryNow: true),
          const UnsentCancellations(1, backendBusy: true),
        );
      });

      test('the backend, while the time it asked for runs and nothing is '
          'sent', () async {
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendBusy(Duration(minutes: 2)));
        await repository.cancel('bkg-7');
        clearInteractions(dataSource);

        now = now.add(const Duration(minutes: 1, seconds: 59));
        expect(
          await repository.sendUnsentCancellations(retryNow: true),
          const UnsentCancellations(1, backendBusy: true),
        );
        verifyNever(() => dataSource.cancelBooking(any()));
      });

      test('a connection again, when that time is over and the request '
          'does not arrive', () async {
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendBusy(Duration(minutes: 2)));
        await repository.cancel('bkg-7');

        now = now.add(const Duration(minutes: 2));
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendUnreachable());
        expect(
          await repository.sendUnsentCancellations(),
          const UnsentCancellations(1),
        );
      });

      test('the backend, when a request of the repository started the '
          'time', () async {
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendUnreachable());
        // Loaded once, so there is a copy to fall back to.
        await repository.getBookings();
        await repository.cancel('bkg-7');
        when(dataSource.fetchBookings)
            .thenThrow(const BackendBusy(Duration(minutes: 2)));
        expect((await repository.getBookings()).backendBusy, isTrue);
        clearInteractions(dataSource);

        expect(
          await repository.sendUnsentCancellations(retryNow: true),
          const UnsentCancellations(1, backendBusy: true),
        );
        verifyNever(() => dataSource.cancelBooking(any()));
      });

      test('nothing, when the last one went through although the one '
          'before it had started the time', () async {
        // Two wait; the first is sent and the second gets the busy answer.
        when(() => dataSource.cancelBooking(any()))
            .thenThrow(const BackendUnreachable());
        await repository.cancel('bkg-7');
        await repository.cancel('bkg-8');
        when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {});
        when(() => dataSource.cancelBooking('bkg-8'))
            .thenThrow(const BackendBusy(Duration(minutes: 2)));
        expect(
          await repository.sendUnsentCancellations(retryNow: true),
          const UnsentCancellations(1, backendBusy: true),
        );

        // The time is over and the backend takes the second one too.
        now = now.add(const Duration(minutes: 2));
        when(() => dataSource.cancelBooking('bkg-8')).thenAnswer((_) async {});
        expect(
          await repository.sendUnsentCancellations(),
          UnsentCancellations.none,
        );
      });

      test('nothing, when the store cannot be read', () async {
        final store = _UnreadableAfterPut();
        repository = _repositoryOn(dataSource, store: store);
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(const BackendBusy(Duration(minutes: 2)));
        await repository.cancel('bkg-7');
        store.readable = false;

        expect(
          await repository.sendUnsentCancellations(),
          UnsentCancellations.none,
        );
      });
    });

    test('an attempt that failed in a way nobody can name waits for a '
        'connection, not for the backend', () async {
      when(() => dataSource.cancelBooking('bkg-7')).thenThrow(Exception('500'));

      expect(
        await repository.cancel('bkg-7'),
        CancelOutcome.waitingForConnection,
      );
    });

    test('is sent later, once, when the connection is back', () async {
      var now = DateTime(2026, 12, 7, 9);
      repository = _repositoryOn(dataSource, now: () => now);
      var online = false;
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {
        if (!online) throw Exception('offline');
      });
      await repository.cancel('bkg-7');

      // Right away the retry is not due yet: no second request.
      expect((await repository.sendUnsentCancellations()).count, 1);
      verify(() => dataSource.cancelBooking('bkg-7')).called(1);

      online = true;
      now = now.add(const Duration(minutes: 1));
      expect((await repository.sendUnsentCancellations()).count, 0);
      expect((await repository.sendUnsentCancellations()).count, 0);
      verify(() => dataSource.cancelBooking('bkg-7')).called(1);
    });

    test('is sent before its retry is due when asked to retry now', () async {
      final now = DateTime(2026, 12, 7, 9);
      repository = _repositoryOn(dataSource, now: () => now);
      var online = false;
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {
        if (!online) throw Exception('offline');
      });
      await repository.cancel('bkg-7');
      verify(() => dataSource.cancelBooking('bkg-7')).called(1);

      // The connection is back, but the clock has not moved.
      online = true;
      expect((await repository.sendUnsentCancellations()).count, 1);
      verifyNever(() => dataSource.cancelBooking('bkg-7'));

      expect(
        (await repository.sendUnsentCancellations(retryNow: true)).count,
        0,
      );
      verify(() => dataSource.cancelBooking('bkg-7')).called(1);
    });

    test('tells how many are waiting: one when it is kept, none when it '
        'was sent later', () async {
      var now = DateTime(2026, 12, 7, 9);
      repository = _repositoryOn(dataSource, now: () => now);
      var online = false;
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {
        if (!online) throw Exception('offline');
      });
      final counts = <int>[];
      final subscription = repository.watchUnsentCancellations().listen(
        counts.add,
      );

      await repository.cancel('bkg-7');
      await pumpEventQueue();
      // Kept and tried once without success: two changes, one number.
      expect(counts, [1]);

      online = true;
      now = now.add(const Duration(minutes: 1));
      await repository.sendUnsentCancellations();
      await pumpEventQueue();
      expect(counts, [1, 0]);

      await subscription.cancel();
    });

    test('a cancellation that is sent at once is not told as waiting '
        'afterwards', () async {
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {});
      final counts = <int>[];
      final subscription = repository.watchUnsentCancellations().listen(
        counts.add,
      );

      await repository.cancel('bkg-7');
      await pumpEventQueue();

      expect(counts.last, 0);
      await subscription.cancel();
    });

    test('a store that cannot be read puts no error on the stream', () async {
      final store = _UnreadableAfterPut();
      repository = _repositoryOn(dataSource, store: store);
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(Exception('offline'));
      final errors = <Object>[];
      final counts = <int>[];
      final subscription = repository.watchUnsentCancellations().listen(
        counts.add,
        onError: errors.add,
      );

      store.readable = false;
      await expectLater(
        repository.cancel('bkg-7'),
        throwsA(isA<BookingException>()),
      );
      await pumpEventQueue();

      expect(errors, isEmpty);
      expect(counts, isEmpty);
      await subscription.cancel();
    });

    test('cancelling the same booking again while it waits does not queue '
        'a second request', () async {
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(Exception('offline'));

      await repository.cancel('bkg-7');
      await repository.cancel('bkg-7');

      expect((await repository.sendUnsentCancellations()).count, 1);
    });

    test(
      'a waiting cancellation does not hold up another booking\'s',
      () async {
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(Exception('offline'));
        when(() => dataSource.cancelBooking('bkg-8')).thenAnswer((_) async {});

        await repository.cancel('bkg-7');

        expect(await repository.cancel('bkg-8'), CancelOutcome.confirmed);
      },
    );

    test('a cancellation made while the list is loading still hides its '
        'booking', () async {
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(Exception('offline'));
      when(dataSource.fetchBookings).thenAnswer((_) async {
        await repository.cancel('bkg-7');
        return [payload('bkg-7'), payload('bkg-8')];
      });

      expect(await listedIds(), ['bkg-8']);
    });

    test(
      'gives up after the attempt limit and lists the booking again',
      () async {
        var now = DateTime(2026, 12, 7, 9);
        repository = _repositoryOn(dataSource, now: () => now);
        when(() => dataSource.cancelBooking('bkg-7'))
            .thenThrow(Exception('offline'));
        await repository.cancel('bkg-7');
        expect(await listedIds(), ['bkg-8']);

        for (
          var attempt = 1;
          attempt < CancellationOutbox.maxAttempts;
          attempt++
        ) {
          now = now.add(const Duration(minutes: 10));
          await repository.sendUnsentCancellations();
        }

        verify(() => dataSource.cancelBooking('bkg-7'))
            .called(CancellationOutbox.maxAttempts);
        expect((await repository.sendUnsentCancellations()).count, 0);
        expect(await listedIds(), ['bkg-7', 'bkg-8']);
      },
    );

    test('the attempt that gives up names the booking, and only that '
        'attempt', () async {
      var now = DateTime(2026, 12, 7, 9);
      repository = _repositoryOn(dataSource, now: () => now);
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(Exception('offline'));
      await repository.cancel('bkg-7');

      // The first attempt was the cancellation itself; the last comes
      // after this loop.
      for (
        var attempt = 2;
        attempt < CancellationOutbox.maxAttempts;
        attempt++
      ) {
        now = now.add(const Duration(minutes: 10));
        expect(
          await repository.sendUnsentCancellations(),
          const UnsentCancellations(1),
        );
      }

      now = now.add(const Duration(minutes: 10));
      expect(
        await repository.sendUnsentCancellations(),
        const UnsentCancellations(0, gaveUp: {'bkg-7'}),
      );
      // The backend never heard of it: the booking is listed again.
      expect(await listedIds(), ['bkg-7', 'bkg-8']);

      now = now.add(const Duration(minutes: 10));
      expect(
        await repository.sendUnsentCancellations(),
        UnsentCancellations.none,
      );
    });

    test(
      'a cancellation that is sent on its last attempt is not named',
      () async {
        var now = DateTime(2026, 12, 7, 9);
        repository = _repositoryOn(dataSource, now: () => now);
        var online = false;
        when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {
          if (!online) throw Exception('offline');
        });
        await repository.cancel('bkg-7');
        for (
          var attempt = 2;
          attempt < CancellationOutbox.maxAttempts;
          attempt++
        ) {
          now = now.add(const Duration(minutes: 10));
          await repository.sendUnsentCancellations();
        }

        online = true;
        now = now.add(const Duration(minutes: 10));
        expect(
          await repository.sendUnsentCancellations(),
          UnsentCancellations.none,
        );
      },
    );

    test('reports a cancellation that could not be kept as a '
        'BookingException, without a request', () {
      repository = _repositoryOn(dataSource, store: _BrokenStore());

      expect(repository.cancel('bkg-7'), throwsA(isA<BookingException>()));
      verifyNever(() => dataSource.cancelBooking(any()));
    });
  });

  group('moving a booking', () {
    final newStart = DateTime(2026, 12, 9, 11);

    test('returns the booking with its new time', () async {
      when(() => dataSource.rescheduleBooking('bkg-7', newStart)).thenAnswer(
        (_) async => {
          'id': 'bkg-7',
          'service_id': 'svc-1',
          'start': newStart.toUtc().toIso8601String(),
        },
      );

      expect(
        await repository.reschedule('bkg-7', newStart),
        Booking(id: 'bkg-7', serviceId: 'svc-1', start: newStart),
      );
    });

    test('reports a time that is not free as unavailable', () {
      when(() => dataSource.rescheduleBooking('bkg-7', newStart))
          .thenThrow(const SlotConflict());

      expect(
        repository.reschedule('bkg-7', newStart),
        throwsA(isA<SlotUnavailableException>()),
      );
    });

    test('reports a booking the backend does not know as not found', () {
      when(() => dataSource.rescheduleBooking('bkg-7', newStart))
          .thenThrow(const BookingMissing());

      expect(
        repository.reschedule('bkg-7', newStart),
        throwsA(isA<BookingNotFoundException>()),
      );
    });

    test('reports a malformed payload as a BookingException', () {
      when(() => dataSource.rescheduleBooking('bkg-7', newStart))
          .thenAnswer((_) async => {'id': 'bkg-7'});

      expect(
        repository.reschedule('bkg-7', newStart),
        throwsA(
          isA<BookingException>().having(
            (e) => e.cause,
            'cause',
            isA<FormatException>(),
          ),
        ),
      );
    });

    test('reports a data source failure as a plain BookingException', () {
      when(() => dataSource.rescheduleBooking('bkg-7', newStart))
          .thenThrow(Exception('offline'));

      expect(
        repository.reschedule('bkg-7', newStart),
        throwsA(
          isA<BookingException>()
              .having((e) => e, 'type', isNot(isA<SlotUnavailableException>()))
              .having((e) => e, 'type', isNot(isA<BookingNotFoundException>())),
        ),
      );
    });
  });

  group('without a connection', () {
    final loadedAt = DateTime(2026, 12, 7, 18, 5);

    Map<String, Object?> payload(String id, {String start = '10:00'}) => {
      'id': id,
      'service_id': 'svc-1',
      'start': '2026-12-08T$start:00Z',
    };

    late InMemoryBookingsCache cache;
    late DateTime now;

    void givenOnline(List<Map<String, Object?>> bookings) =>
        when(dataSource.fetchBookings).thenAnswer((_) async => bookings);

    void givenOffline() =>
        when(dataSource.fetchBookings).thenThrow(Exception('offline'));

    Future<List<String>> listedIds() async => [
      for (final booking in (await repository.getBookings()).bookings)
        booking.id,
    ];

    setUp(() {
      cache = InMemoryBookingsCache();
      now = loadedAt;
      repository = _repositoryOn(dataSource, cache: cache, now: () => now);
      givenOnline([payload('bkg-7'), payload('bkg-8')]);
    });

    test('bookings from the backend are not marked as a copy', () async {
      expect((await repository.getBookings()).savedAt, isNull);
    });

    test('returns the bookings of the last load and says from when', () async {
      final loaded = await repository.getBookings();
      givenOffline();
      now = loadedAt.add(const Duration(hours: 3));

      final snapshot = await repository.getBookings();

      expect(snapshot.bookings, loaded.bookings);
      expect(snapshot.savedAt, loadedAt);
      expect(snapshot.savedAt?.isUtc, isFalse);
      // Not reachable is not "busy".
      expect(snapshot.backendBusy, isFalse);
    });

    test('also after a restart', () async {
      await repository.getBookings();
      givenOffline();

      // The cache is what a restart leaves behind.
      final restarted = _repositoryOn(dataSource, cache: cache);

      expect((await restarted.getBookings()).savedAt, loadedAt);
    });

    test('fails as before when the bookings were never loaded', () {
      givenOffline();

      expect(repository.getBookings(), throwsA(isA<BookingException>()));
    });

    test('an answer that cannot be read does not replace the copy', () async {
      await repository.getBookings();
      givenOnline([
        {'id': 'bkg-9'},
      ]);
      await expectLater(
        repository.getBookings(),
        throwsA(isA<BookingException>()),
      );
      givenOffline();

      expect(await listedIds(), ['bkg-7', 'bkg-8']);
    });

    test('a newer answer replaces the copy', () async {
      await repository.getBookings();
      givenOnline([payload('bkg-8')]);
      now = loadedAt.add(const Duration(hours: 1));
      await repository.getBookings();
      givenOffline();

      final snapshot = await repository.getBookings();

      expect(snapshot.bookings.single.id, 'bkg-8');
      expect(snapshot.savedAt, now);
    });

    test('a booking cancelled without a connection is not in the copy, '
        'while it waits and after it was sent', () async {
      await repository.getBookings();
      givenOffline();
      var online = false;
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {
        if (!online) throw Exception('offline');
      });

      await repository.cancel('bkg-7');
      expect(await listedIds(), ['bkg-8']);

      // The cancellation gets through, the list still does not.
      online = true;
      now = now.add(const Duration(minutes: 1));
      expect((await repository.sendUnsentCancellations()).count, 0);
      expect(await listedIds(), ['bkg-8']);
    });

    test('a booking made since the last load is in the copy', () async {
      await repository.getBookings();
      final start = DateTime.utc(2026, 12, 8, 12);
      when(() => dataSource.createBooking('svc-1', start))
          .thenAnswer((_) async => payload('bkg-9', start: '12:00'));

      await repository.book('svc-1', start);
      givenOffline();

      final snapshot = await repository.getBookings();
      expect(await listedIds(), ['bkg-7', 'bkg-8', 'bkg-9']);
      // Still the moment of the last full load.
      expect(snapshot.savedAt, loadedAt);
    });

    test('a booking moved since the last load has its new time', () async {
      await repository.getBookings();
      final start = DateTime.utc(2026, 12, 8, 15);
      when(() => dataSource.rescheduleBooking('bkg-7', start))
          .thenAnswer((_) async => payload('bkg-7', start: '15:00'));

      await repository.reschedule('bkg-7', start);
      givenOffline();

      final bookings = (await repository.getBookings()).bookings;
      expect(bookings, hasLength(2));
      expect(
        bookings
            .singleWhere((booking) => booking.id == 'bkg-7')
            .start
            .isAtSameMomentAs(start),
        isTrue,
      );
    });

    test('booking works when the bookings were never loaded', () async {
      final start = DateTime.utc(2026, 12, 8, 12);
      when(() => dataSource.createBooking('svc-1', start))
          .thenAnswer((_) async => payload('bkg-9', start: '12:00'));

      await repository.book('svc-1', start);

      // One booking is not the list: there is still no copy to show.
      expect(await cache.read(), isNull);
    });
  });

  group('free times without a connection', () {
    // A Monday evening.
    final loadedAt = DateTime(2026, 12, 7, 18, 5);
    final ten = DateTime(2026, 12, 8, 10);
    final eleven = DateTime(2026, 12, 8, 11);
    final payload = <Map<String, Object?>>[
      {'start': ten.toUtc().toIso8601String(), 'is_taken': false},
      {'start': eleven.toUtc().toIso8601String(), 'is_taken': false},
    ];

    late SlotsCache slotsCache;
    late BookingsCache cache;
    late DateTime now;

    setUp(() {
      slotsCache = InMemorySlotsCache();
      cache = InMemoryBookingsCache();
      now = loadedAt;
      repository = _repositoryOn(
        dataSource,
        cache: cache,
        slotsCache: slotsCache,
        now: () => now,
      );
    });

    void givenNoConnection() {
      when(
        () => dataSource.fetchSlots(
          any(),
          from: any(named: 'from'),
          to: any(named: 'to'),
        ),
      ).thenThrow(Exception('offline'));
    }

    test('fresh times carry no date and are kept', () async {
      givenPayload(payload);

      final snapshot = await repository.getSlots('svc-1', from: _from, to: _to);

      expect(snapshot.savedAt, isNull);
      final copy = await slotsCache.read('svc-1');
      expect(copy?.slots, payload);
      expect(copy?.savedAt, loadedAt);
    });

    test('returns the times of the last load and says from when', () async {
      givenPayload(payload);
      await getSlots();
      givenNoConnection();
      now = loadedAt.add(const Duration(hours: 14));

      final snapshot = await repository.getSlots('svc-1', from: _from, to: _to);

      expect(snapshot.slots, [TimeSlot(start: ten), TimeSlot(start: eleven)]);
      expect(snapshot.savedAt, loadedAt);
      expect(snapshot.savedAt!.isUtc, isFalse);
    });

    test('is a failure for a service whose times were never loaded', () async {
      givenPayload(payload);
      await getSlots();
      givenNoConnection();

      expect(
        repository.getSlots('svc-2', from: _from, to: _to),
        throwsA(isA<BookingException>()),
      );
    });

    test('a payload that cannot be read does not replace the copy', () async {
      givenPayload(payload);
      await getSlots();
      givenPayload([
        {'start': 'tomorrow morning'},
      ]);

      await expectLater(getSlots(), throwsA(isA<BookingException>()));

      expect((await slotsCache.read('svc-1'))?.slots, payload);
    });

    test('reports a copy that cannot be understood as a failure', () async {
      await slotsCache.write('svc-1', (
        savedAt: loadedAt,
        slots: [
          {'start': 7},
        ],
      ));
      givenNoConnection();

      expect(getSlots(), throwsA(isA<BookingException>()));
    });

    test('a time booked on this device is taken in the copy', () async {
      givenPayload(payload);
      await getSlots();
      when(() => dataSource.createBooking('svc-1', ten)).thenAnswer(
        (_) async => {
          'id': 'bkg-7',
          'service_id': 'svc-1',
          'start': ten.toUtc().toIso8601String(),
        },
      );
      await repository.book('svc-1', ten);
      givenNoConnection();

      final snapshot = await repository.getSlots('svc-1', from: _from, to: _to);

      expect(snapshot.slots, [
        TimeSlot(start: ten, isTaken: true),
        TimeSlot(start: eleven),
      ]);
      expect(snapshot.savedAt, loadedAt);
    });

    test('the time a booking was moved to is taken in the copy; the time '
        'it gave up stays as the backend last said', () async {
      givenPayload([
        {'start': ten.toUtc().toIso8601String(), 'is_taken': true},
        {'start': eleven.toUtc().toIso8601String(), 'is_taken': false},
      ]);
      await getSlots();
      when(() => dataSource.rescheduleBooking('bkg-7', eleven)).thenAnswer(
        (_) async => {
          'id': 'bkg-7',
          'service_id': 'svc-1',
          'start': eleven.toUtc().toIso8601String(),
        },
      );
      await repository.reschedule('bkg-7', eleven);
      givenNoConnection();

      expect(await getSlots(), [
        TimeSlot(start: ten, isTaken: true),
        TimeSlot(start: eleven, isTaken: true),
      ]);
    });

    test('booking works when no times were kept', () async {
      when(() => dataSource.createBooking('svc-1', ten)).thenAnswer(
        (_) async => {
          'id': 'bkg-7',
          'service_id': 'svc-1',
          'start': ten.toUtc().toIso8601String(),
        },
      );

      await repository.book('svc-1', ten);

      expect(await slotsCache.read('svc-1'), isNull);
    });
  });

  group('a busy backend', () {
    // A Monday evening.
    final loadedAt = DateTime(2026, 12, 7, 18, 5);
    final ten = DateTime(2026, 12, 8, 10);
    const twoMinutes = Duration(minutes: 2);

    final bookingsPayload = <Map<String, Object?>>[
      {
        'id': 'bkg-7',
        'service_id': 'svc-1',
        'start': ten.toUtc().toIso8601String(),
      },
    ];
    final slotsPayload = <Map<String, Object?>>[
      {'start': ten.toUtc().toIso8601String(), 'is_taken': false},
    ];

    late DateTime now;
    late bool busy;

    /// Answers [answer], or that the backend is busy for two minutes while
    /// [busy] is set.
    Future<T> Function(Invocation) unlessBusy<T>(T answer) => (_) async {
      if (busy) throw const BackendBusy(twoMinutes);
      return answer;
    };

    setUp(() {
      now = loadedAt;
      busy = false;
      repository = _repositoryOn(dataSource, now: () => now);
      when(dataSource.fetchBookings).thenAnswer(unlessBusy(bookingsPayload));
      when(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
          .thenAnswer(unlessBusy(slotsPayload));
      when(() => dataSource.cancelBooking(any()))
          .thenAnswer(unlessBusy<void>(null));
      when(() => dataSource.createBooking('svc-1', ten))
          .thenAnswer(unlessBusy(bookingsPayload.single));
      when(() => dataSource.rescheduleBooking('bkg-7', ten))
          .thenAnswer(unlessBusy(bookingsPayload.single));
    });

    int bookingsRequests() => verify(dataSource.fetchBookings).callCount;

    int slotsRequests() =>
        verify(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
            .callCount;

    /// Lets one request for the bookings meet a busy backend. After it the
    /// backend would answer again, but has asked for two minutes.
    Future<void> meetBusyBackend() async {
      busy = true;
      await expectLater(
        repository.getBookings(),
        throwsA(isA<BookingException>()),
      );
      busy = false;
      expect(bookingsRequests(), 1);
    }

    test('shows the bookings of the last load', () async {
      await repository.getBookings();
      busy = true;
      now = now.add(const Duration(hours: 1));

      final snapshot = await repository.getBookings();

      expect(snapshot.bookings.single.id, 'bkg-7');
      expect(snapshot.savedAt, loadedAt);
    });

    test('says that the copy is shown because the backend is busy, for the '
        'answer itself and for every load the pause holds back', () async {
      expect((await repository.getBookings()).backendBusy, isFalse);
      busy = true;
      // The backend's own answer.
      expect((await repository.getBookings()).backendBusy, isTrue);
      busy = false;
      expect(bookingsRequests(), 2);

      // Not asked: the pause is on.
      now = now.add(const Duration(minutes: 1));
      expect((await repository.getBookings()).backendBusy, isTrue);
      verifyNever(dataSource.fetchBookings);

      now = now.add(const Duration(minutes: 1));
      final fresh = await repository.getBookings();
      expect(fresh.savedAt, isNull);
      expect(fresh.backendBusy, isFalse);
    });

    test('a backend that cannot be reached after a busy one is "no '
        'connection" again', () async {
      await repository.getBookings();
      busy = true;
      await repository.getBookings();
      busy = false;

      now = now.add(twoMinutes);
      when(dataSource.fetchBookings).thenThrow(Exception('offline'));
      final snapshot = await repository.getBookings();

      expect(snapshot.savedAt, loadedAt);
      expect(snapshot.backendBusy, isFalse);
    });

    test('is not asked for the bookings again before the time it asked for '
        'is over', () async {
      await repository.getBookings();
      busy = true;
      await repository.getBookings();
      busy = false;
      expect(bookingsRequests(), 2);

      // "Try again" a minute later: still the copy, without a request.
      now = now.add(const Duration(minutes: 1));
      expect((await repository.getBookings()).savedAt, loadedAt);
      verifyNever(dataSource.fetchBookings);

      now = now.add(const Duration(minutes: 1));
      expect((await repository.getBookings()).savedAt, isNull);
      expect(bookingsRequests(), 1);
    });

    test('without a copy the load fails, and fails without a request until '
        'the time is over', () async {
      await meetBusyBackend();

      now = now.add(const Duration(seconds: 119));
      await expectLater(
        repository.getBookings(),
        throwsA(
          isA<BookingException>().having(
            (e) => e.cause,
            'cause',
            isA<BackendBusy>().having(
              (busy) => busy.retryAfter,
              'retryAfter',
              const Duration(seconds: 1),
            ),
          ),
        ),
      );
      verifyNever(dataSource.fetchBookings);

      now = now.add(const Duration(seconds: 1));
      expect((await repository.getBookings()).bookings, hasLength(1));
    });

    test('shows the free times of the last load and does not ask again '
        'before the time is over', () async {
      await repository.getSlots('svc-1', from: _from, to: _to);
      busy = true;
      final copy = await repository.getSlots('svc-1', from: _from, to: _to);
      busy = false;
      expect(copy.savedAt, loadedAt);
      expect(slotsRequests(), 2);

      now = now.add(const Duration(minutes: 1));
      final again = await repository.getSlots('svc-1', from: _from, to: _to);
      expect(again.savedAt, loadedAt);
      verifyNever(() => dataSource.fetchSlots('svc-1', from: _from, to: _to));

      now = now.add(const Duration(minutes: 1));
      final fresh = await repository.getSlots('svc-1', from: _from, to: _to);
      expect(fresh.savedAt, isNull);
      expect(slotsRequests(), 1);
    });

    test('says the same about the free times: busy for the answer itself '
        'and for a load the pause holds back, not when the backend cannot '
        'be reached', () async {
      Future<SlotsSnapshot> getSlots() =>
          repository.getSlots('svc-1', from: _from, to: _to);

      expect((await getSlots()).backendBusy, isFalse);
      busy = true;
      // The backend's own answer.
      expect((await getSlots()).backendBusy, isTrue);
      busy = false;
      expect(slotsRequests(), 2);

      // Not asked: the pause is on.
      now = now.add(const Duration(minutes: 1));
      final held = await getSlots();
      expect(held.savedAt, loadedAt);
      expect(held.backendBusy, isTrue);
      verifyNever(() => dataSource.fetchSlots('svc-1', from: _from, to: _to));

      // The pause is over, and now there is no connection.
      now = now.add(const Duration(minutes: 1));
      when(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
          .thenThrow(Exception('offline'));
      final offline = await getSlots();
      expect(offline.savedAt, loadedAt);
      expect(offline.backendBusy, isFalse);
    });

    test('has asked every kind of request to stay away, not only the one '
        'that got the answer', () async {
      await meetBusyBackend();

      await expectLater(
        repository.getSlots('svc-1', from: _from, to: _to),
        throwsA(isA<BookingException>()),
      );
      await expectLater(
        repository.book('svc-1', ten),
        throwsA(isA<BookingException>()),
      );
      await expectLater(
        repository.reschedule('bkg-7', ten),
        throwsA(isA<BookingException>()),
      );

      verifyNever(() => dataSource.fetchSlots('svc-1', from: _from, to: _to));
      verifyNever(() => dataSource.createBooking(any(), any()));
      verifyNever(() => dataSource.rescheduleBooking(any(), any()));
    });

    test('a cancellation made meanwhile is kept, and sent when the time is '
        'over', () async {
      await meetBusyBackend();

      // The backend was not even asked, and it is still the reason.
      expect(await repository.cancel('bkg-7'), CancelOutcome.waitingForBackend);
      // Coming back to the app does not send it earlier.
      expect(
        (await repository.sendUnsentCancellations(retryNow: true)).count,
        1,
      );
      verifyNever(() => dataSource.cancelBooking(any()));

      now = now.add(twoMinutes);
      expect((await repository.sendUnsentCancellations()).count, 0);
      verify(() => dataSource.cancelBooking('bkg-7')).called(1);
    });

    test('a busy answer to a cancellation holds the loads back '
        'too', () async {
      await repository.getBookings();
      busy = true;
      await repository.cancel('bkg-7');
      busy = false;
      clearInteractions(dataSource);

      expect((await repository.getBookings()).savedAt, loadedAt);
      verifyNever(dataSource.fetchBookings);
    });

    for (final (name, request) in [
      ('booking', (BookingRepositoryImpl r) => r.book('svc-1', ten)),
      (
        'moving a booking',
        (BookingRepositoryImpl r) => r.reschedule('bkg-7', ten),
      ),
    ]) {
      test('$name fails at a busy backend like without a connection, and '
          'starts the time as well', () async {
        busy = true;
        await expectLater(
          request(repository),
          throwsA(isA<BookingException>()),
        );
        busy = false;

        await expectLater(
          repository.getBookings(),
          throwsA(isA<BookingException>()),
        );
        verifyNever(dataSource.fetchBookings);

        // When the time is over the same request goes through.
        now = now.add(twoMinutes);
        expect((await request(repository)).id, 'bkg-7');
      });
    }

    test('is asked again after 15 minutes when it asked for more', () async {
      when(dataSource.fetchBookings).thenAnswer((_) async {
        if (busy) throw const BackendBusy(Duration(days: 1));
        return bookingsPayload;
      });
      await meetBusyBackend();

      now = now.add(BackendPause.longest - const Duration(seconds: 1));
      await expectLater(
        repository.getBookings(),
        throwsA(isA<BookingException>()),
      );
      verifyNever(dataSource.fetchBookings);

      now = now.add(const Duration(seconds: 1));
      expect((await repository.getBookings()).bookings, hasLength(1));
    });

    test('a backend that cannot be reached starts no such time', () async {
      when(dataSource.fetchBookings).thenThrow(Exception('offline'));
      await expectLater(
        repository.getBookings(),
        throwsA(isA<BookingException>()),
      );

      when(dataSource.fetchBookings).thenAnswer((_) async => bookingsPayload);
      expect((await repository.getBookings()).bookings, hasLength(1));
    });
  });

  group('the sample data source', () {
    late BookingRepositoryImpl sample;

    setUp(() => sample = _repositoryOn(InMemoryBookingDataSource()));

    test('matches the wire format and stays inside the range', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;

      expect(slots, isNotEmpty);
      expect(slots.any((slot) => !slot.isTaken), isTrue);
      for (final slot in slots) {
        expect(slot.start.isBefore(_from), isFalse);
        expect(slot.start.isBefore(_to), isTrue);
      }
    });

    test('is closed on Sundays', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;

      expect(
        slots.where((slot) => slot.start.weekday == DateTime.sunday),
        isEmpty,
      );
    });

    test('marks a booked time as taken, for every service', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.firstWhere((slot) => !slot.isTaken);

      final booking = await sample.book('svc-1', free.start);

      expect(booking.serviceId, 'svc-1');
      expect(booking.start, free.start);
      final after = (await sample.getSlots(
        'svc-2',
        from: _from,
        to: _to,
      )).slots;
      expect(
        after.singleWhere((slot) => slot.start == free.start).isTaken,
        isTrue,
      );
    });

    test('refuses a time that is already taken', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.firstWhere((slot) => !slot.isTaken);
      final taken = slots.firstWhere((slot) => slot.isTaken);
      await sample.book('svc-1', free.start);

      expect(
        sample.book('svc-2', free.start),
        throwsA(isA<SlotUnavailableException>()),
      );
      expect(
        sample.book('svc-1', taken.start),
        throwsA(isA<SlotUnavailableException>()),
      );
    });

    test('lists the bookings that were made', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.where((slot) => !slot.isTaken).toList();
      expect((await sample.getBookings()).bookings, isEmpty);

      final first = await sample.book('svc-1', free[0].start);
      final second = await sample.book('svc-2', free[1].start);

      expect((await sample.getBookings()).bookings, [first, second]);
    });

    test('frees the time of a cancelled booking', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.firstWhere((slot) => !slot.isTaken);
      final booking = await sample.book('svc-1', free.start);

      await sample.cancel(booking.id);

      expect((await sample.getBookings()).bookings, isEmpty);
      final after = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      expect(
        after.singleWhere((slot) => slot.start == free.start).isTaken,
        isFalse,
      );
    });

    test('does not reuse the id of a cancelled booking', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.firstWhere((slot) => !slot.isTaken);
      final cancelled = await sample.book('svc-1', free.start);
      await sample.cancel(cancelled.id);

      final rebooked = await sample.book('svc-1', free.start);

      expect(rebooked.id, isNot(cancelled.id));
    });

    test('cancelling an unknown booking succeeds', () {
      expect(sample.cancel('bkg-none'), completes);
    });

    test('moves a booking: same id, new time taken, old time free', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.where((slot) => !slot.isTaken).toList();
      final booking = await sample.book('svc-1', free[0].start);

      final moved = await sample.reschedule(booking.id, free[1].start);

      expect(
        moved,
        Booking(id: booking.id, serviceId: 'svc-1', start: free[1].start),
      );
      expect((await sample.getBookings()).bookings, [moved]);
      final after = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      bool isTaken(DateTime start) =>
          after.singleWhere((slot) => slot.start == start).isTaken;
      expect(isTaken(free[0].start), isFalse);
      expect(isTaken(free[1].start), isTrue);
    });

    test('leaves a booking as it was when the new time is not free', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.where((slot) => !slot.isTaken).toList();
      final booking = await sample.book('svc-1', free[0].start);
      await sample.book('svc-2', free[1].start);

      await expectLater(
        sample.reschedule(booking.id, free[1].start),
        throwsA(isA<SlotUnavailableException>()),
      );
      await expectLater(
        sample.reschedule(booking.id, DateTime(2026, 12, 8, 20)),
        throwsA(isA<SlotUnavailableException>()),
      );

      expect((await sample.getBookings()).bookings.first, booking);
    });

    test('moving a booking to its own time changes nothing', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.firstWhere((slot) => !slot.isTaken);
      final booking = await sample.book('svc-1', free.start);

      expect(await sample.reschedule(booking.id, free.start), booking);
    });

    test('does not know a booking that was cancelled', () async {
      final slots = (await sample.getSlots(
        'svc-1',
        from: _from,
        to: _to,
      )).slots;
      final free = slots.where((slot) => !slot.isTaken).toList();
      final booking = await sample.book('svc-1', free[0].start);
      await sample.cancel(booking.id);

      expect(
        sample.reschedule(booking.id, free[1].start),
        throwsA(isA<BookingNotFoundException>()),
      );
    });

    test('refuses a time that is not on the schedule', () {
      expect(
        sample.book('svc-1', DateTime(2026, 12, 8, 10, 20)),
        throwsA(isA<SlotUnavailableException>()),
      );
      expect(
        sample.book('svc-1', DateTime(2026, 12, 8, 20)),
        throwsA(isA<SlotUnavailableException>()),
      );
    });
  });
}
