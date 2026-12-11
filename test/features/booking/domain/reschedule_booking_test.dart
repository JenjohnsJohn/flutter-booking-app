import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/cancel_booking.dart';
import 'package:booking_app/features/booking/domain/usecases/reschedule_booking.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

final _now = DateTime(2026, 12, 8, 9);
final _booking = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 8, 14),
);
final _newStart = DateTime(2026, 12, 9, 10);
final _moved = Booking(id: 'bkg-1', serviceId: 'svc-1', start: _newStart);

void main() {
  late _MockBookingRepository repository;

  RescheduleBooking useCase({DateTime? now}) =>
      RescheduleBooking(repository, now: () => now ?? _now);

  setUp(() {
    repository = _MockBookingRepository();
    when(() => repository.reschedule(any(), any()))
        .thenAnswer((_) async => _moved);
  });

  setUpAll(() => registerFallbackValue(_now));

  test('moves the booking and returns it with its new time', () async {
    expect(await useCase()(_booking, _newStart), _moved);

    verify(() => repository.reschedule('bkg-1', _newStart)).called(1);
  });

  test('follows the same notice period as cancelling', () {
    expect(RescheduleBooking.notice, CancelBooking.notice);
  });

  test('still moves a booking exactly at the notice period', () async {
    final now = _booking.start.subtract(RescheduleBooking.notice);

    expect(await useCase(now: now)(_booking, _newStart), _moved);
  });

  test('refuses a booking that starts too soon, without a request', () {
    final now = _booking.start
        .subtract(RescheduleBooking.notice)
        .add(const Duration(minutes: 1));

    expect(
      useCase(now: now)(_booking, _newStart),
      throwsA(isA<RescheduleTooLateException>()),
    );
    verifyNever(() => repository.reschedule(any(), any()));
  });

  test('refuses a new time inside the lead time, without a request', () {
    expect(
      useCase()(_booking, _now.add(const Duration(minutes: 29))),
      throwsA(isA<SlotUnavailableException>()),
    );
    verifyNever(() => repository.reschedule(any(), any()));
  });

  test('accepts a new time exactly at the lead time', () async {
    final newStart = _now.add(const Duration(minutes: 30));

    await useCase()(_booking, newStart);

    verify(() => repository.reschedule('bkg-1', newStart)).called(1);
  });

  test('returns the booking as it is when the time does not change', () async {
    expect(await useCase()(_booking, _booking.start.toUtc()), _booking);

    verifyNever(() => repository.reschedule(any(), any()));
  });

  test('passes on what the repository reports', () {
    when(() => repository.reschedule(any(), any()))
        .thenThrow(const BookingNotFoundException());

    expect(
      useCase()(_booking, _newStart),
      throwsA(isA<BookingNotFoundException>()),
    );
  });
}
