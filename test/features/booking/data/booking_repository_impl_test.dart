import 'package:booking_app/features/booking/data/datasources/booking_data_source.dart';
import 'package:booking_app/features/booking/data/repositories/booking_repository_impl.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingDataSource extends Mock implements BookingDataSource {}

final _from = DateTime(2026, 12, 8, 9, 15);
final _to = DateTime(2026, 12, 15, 9, 15);

void main() {
  late _MockBookingDataSource dataSource;
  late BookingRepositoryImpl repository;

  setUp(() {
    dataSource = _MockBookingDataSource();
    repository = BookingRepositoryImpl(dataSource);
  });

  void givenPayload(List<Map<String, Object?>> payload) {
    when(() => dataSource.fetchSlots('svc-1', from: _from, to: _to))
        .thenAnswer((_) async => payload);
  }

  Future<List<TimeSlot>> getSlots() =>
      repository.getSlots('svc-1', from: _from, to: _to);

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

      final booking = (await repository.getBookings()).single;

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
    test('asks the data source to cancel it', () async {
      when(() => dataSource.cancelBooking('bkg-7')).thenAnswer((_) async {});

      await repository.cancel('bkg-7');

      verify(() => dataSource.cancelBooking('bkg-7')).called(1);
    });

    test('reports a data source failure as a BookingException', () {
      when(() => dataSource.cancelBooking('bkg-7'))
          .thenThrow(Exception('offline'));

      expect(repository.cancel('bkg-7'), throwsA(isA<BookingException>()));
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

  group('the sample data source', () {
    late BookingRepositoryImpl sample;

    setUp(() => sample = BookingRepositoryImpl(InMemoryBookingDataSource()));

    test('matches the wire format and stays inside the range', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);

      expect(slots, isNotEmpty);
      expect(slots.any((slot) => !slot.isTaken), isTrue);
      for (final slot in slots) {
        expect(slot.start.isBefore(_from), isFalse);
        expect(slot.start.isBefore(_to), isTrue);
      }
    });

    test('is closed on Sundays', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);

      expect(
        slots.where((slot) => slot.start.weekday == DateTime.sunday),
        isEmpty,
      );
    });

    test('marks a booked time as taken, for every service', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
      final free = slots.firstWhere((slot) => !slot.isTaken);

      final booking = await sample.book('svc-1', free.start);

      expect(booking.serviceId, 'svc-1');
      expect(booking.start, free.start);
      final after = await sample.getSlots('svc-2', from: _from, to: _to);
      expect(
        after.singleWhere((slot) => slot.start == free.start).isTaken,
        isTrue,
      );
    });

    test('refuses a time that is already taken', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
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
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
      final free = slots.where((slot) => !slot.isTaken).toList();
      expect(await sample.getBookings(), isEmpty);

      final first = await sample.book('svc-1', free[0].start);
      final second = await sample.book('svc-2', free[1].start);

      expect(await sample.getBookings(), [first, second]);
    });

    test('frees the time of a cancelled booking', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
      final free = slots.firstWhere((slot) => !slot.isTaken);
      final booking = await sample.book('svc-1', free.start);

      await sample.cancel(booking.id);

      expect(await sample.getBookings(), isEmpty);
      final after = await sample.getSlots('svc-1', from: _from, to: _to);
      expect(
        after.singleWhere((slot) => slot.start == free.start).isTaken,
        isFalse,
      );
    });

    test('does not reuse the id of a cancelled booking', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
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
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
      final free = slots.where((slot) => !slot.isTaken).toList();
      final booking = await sample.book('svc-1', free[0].start);

      final moved = await sample.reschedule(booking.id, free[1].start);

      expect(
        moved,
        Booking(id: booking.id, serviceId: 'svc-1', start: free[1].start),
      );
      expect(await sample.getBookings(), [moved]);
      final after = await sample.getSlots('svc-1', from: _from, to: _to);
      bool isTaken(DateTime start) =>
          after.singleWhere((slot) => slot.start == start).isTaken;
      expect(isTaken(free[0].start), isFalse);
      expect(isTaken(free[1].start), isTrue);
    });

    test('leaves a booking as it was when the new time is not free', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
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

      expect((await sample.getBookings()).first, booking);
    });

    test('moving a booking to its own time changes nothing', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
      final free = slots.firstWhere((slot) => !slot.isTaken);
      final booking = await sample.book('svc-1', free.start);

      expect(await sample.reschedule(booking.id, free.start), booking);
    });

    test('does not know a booking that was cancelled', () async {
      final slots = await sample.getSlots('svc-1', from: _from, to: _to);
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
