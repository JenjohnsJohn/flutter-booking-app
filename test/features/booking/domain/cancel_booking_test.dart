import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/cancel_booking.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

/// A Tuesday morning.
final _now = DateTime(2026, 12, 8, 8, 45);

Booking _bookingAt(DateTime start) =>
    Booking(id: 'bkg-1', serviceId: 'svc-1', start: start);

void main() {
  late _MockBookingRepository repository;
  late CancelBooking cancelBooking;

  setUp(() {
    repository = _MockBookingRepository();
    cancelBooking = CancelBooking(repository, now: () => _now);
    when(() => repository.cancel(any()))
        .thenAnswer((_) async => CancelOutcome.confirmed);
  });

  test('cancels a booking that is far enough ahead', () async {
    final outcome = await cancelBooking(_bookingAt(DateTime(2026, 12, 9, 10)));

    expect(outcome, CancelOutcome.confirmed);
    verify(() => repository.cancel('bkg-1')).called(1);
  });

  test('passes on that the cancellation waits for a connection', () async {
    when(() => repository.cancel(any()))
        .thenAnswer((_) async => CancelOutcome.waitingForConnection);

    expect(
      await cancelBooking(_bookingAt(DateTime(2026, 12, 9, 10))),
      CancelOutcome.waitingForConnection,
    );
  });

  test('still cancels exactly two hours before the start', () async {
    await cancelBooking(_bookingAt(_now.add(CancelBooking.notice)));

    verify(() => repository.cancel('bkg-1')).called(1);
  });

  test('refuses inside the notice period without a request', () {
    final start = _now
        .add(CancelBooking.notice)
        .subtract(const Duration(minutes: 1));

    expect(
      cancelBooking(_bookingAt(start)),
      throwsA(isA<CancellationTooLateException>()),
    );
    verifyNever(() => repository.cancel(any()));
  });

  test('refuses a booking that has already started', () {
    expect(
      cancelBooking(_bookingAt(DateTime(2026, 12, 8, 8))),
      throwsA(isA<CancellationTooLateException>()),
    );
  });

  test('passes a failure of the repository on', () {
    when(() => repository.cancel(any()))
        .thenThrow(const BookingException('offline'));

    expect(
      cancelBooking(_bookingAt(DateTime(2026, 12, 9, 10))),
      throwsA(
        isA<BookingException>().having(
          (e) => e,
          'type',
          isNot(isA<CancellationTooLateException>()),
        ),
      ),
    );
  });
}
