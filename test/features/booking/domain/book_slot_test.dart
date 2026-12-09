import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/book_slot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

/// A Tuesday morning; with 30 minutes' notice, 09:15 is the earliest start.
final _now = DateTime(2026, 12, 8, 8, 45);

void main() {
  late _MockBookingRepository repository;
  late BookSlot bookSlot;

  setUp(() {
    repository = _MockBookingRepository();
    bookSlot = BookSlot(repository, now: () => _now);
  });

  test('books the time and returns the confirmed booking', () async {
    final start = DateTime(2026, 12, 8, 10);
    final booking = Booking(id: 'bkg-1', serviceId: 'svc-1', start: start);
    when(() => repository.book('svc-1', start))
        .thenAnswer((_) async => booking);

    expect(await bookSlot('svc-1', start), booking);
  });

  test('accepts a time that starts exactly at the notice period', () async {
    final start = DateTime(2026, 12, 8, 9, 15);
    when(() => repository.book('svc-1', start)).thenAnswer(
      (_) async => Booking(id: 'bkg-1', serviceId: 'svc-1', start: start),
    );

    await bookSlot('svc-1', start);

    verify(() => repository.book('svc-1', start)).called(1);
  });

  test('refuses a time inside the notice period without a request', () {
    final start = DateTime(2026, 12, 8, 9);

    expect(bookSlot('svc-1', start), throwsA(isA<SlotUnavailableException>()));
    verifyNever(() => repository.book(any(), any()));
  });

  test('passes on that the time was taken in the meantime', () {
    final start = DateTime(2026, 12, 8, 10);
    when(() => repository.book('svc-1', start))
        .thenThrow(const SlotUnavailableException());

    expect(bookSlot('svc-1', start), throwsA(isA<SlotUnavailableException>()));
  });
}
