import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/book_slot.dart';
import 'package:booking_app/features/booking/presentation/cubit/confirm_booking_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockBookSlot extends Mock implements BookSlot {}

final _start = DateTime(2026, 12, 8, 10);
final _booking = Booking(id: 'bkg-1', serviceId: 'svc-1', start: _start);

void main() {
  late _MockBookSlot bookSlot;

  setUp(() => bookSlot = _MockBookSlot());

  test('starts ready to confirm', () {
    expect(ConfirmBookingCubit(bookSlot).state, const ConfirmBookingReady());
  });

  blocTest<ConfirmBookingCubit, ConfirmBookingState>(
    'emits the confirmed booking',
    setUp: () =>
        when(() => bookSlot('svc-1', _start)).thenAnswer((_) async => _booking),
    build: () => ConfirmBookingCubit(bookSlot),
    act: (cubit) => cubit.confirm('svc-1', _start),
    expect: () => [
      const ConfirmBookingSubmitting(),
      ConfirmBookingConfirmed(_booking),
    ],
  );

  blocTest<ConfirmBookingCubit, ConfirmBookingState>(
    'tells a time that is gone apart from a failure',
    setUp: () =>
        when(() => bookSlot('svc-1', _start))
            .thenThrow(const SlotUnavailableException()),
    build: () => ConfirmBookingCubit(bookSlot),
    act: (cubit) => cubit.confirm('svc-1', _start),
    expect: () => const [
      ConfirmBookingSubmitting(),
      ConfirmBookingSlotUnavailable(),
    ],
  );

  blocTest<ConfirmBookingCubit, ConfirmBookingState>(
    'books on a second attempt after a failure',
    setUp: () {
      var calls = 0;
      when(() => bookSlot('svc-1', _start)).thenAnswer((_) async {
        if (calls++ == 0) throw const BookingException('offline');
        return _booking;
      });
    },
    build: () => ConfirmBookingCubit(bookSlot),
    act: (cubit) async {
      await cubit.confirm('svc-1', _start);
      await cubit.confirm('svc-1', _start);
    },
    expect: () => [
      const ConfirmBookingSubmitting(),
      const ConfirmBookingFailure(),
      const ConfirmBookingSubmitting(),
      ConfirmBookingConfirmed(_booking),
    ],
  );

  blocTest<ConfirmBookingCubit, ConfirmBookingState>(
    'sends one request when confirm is called twice in a row',
    setUp: () {
      final response = Completer<Booking>();
      when(() => bookSlot('svc-1', _start)).thenAnswer((_) => response.future);
      addTearDown(() => response.complete(_booking));
    },
    build: () => ConfirmBookingCubit(bookSlot),
    act: (cubit) {
      unawaited(cubit.confirm('svc-1', _start));
      unawaited(cubit.confirm('svc-1', _start));
    },
    expect: () => const [ConfirmBookingSubmitting()],
    verify: (_) => verify(() => bookSlot('svc-1', _start)).called(1),
  );

  blocTest<ConfirmBookingCubit, ConfirmBookingState>(
    'does not book again once the booking is confirmed',
    setUp: () =>
        when(() => bookSlot('svc-1', _start)).thenAnswer((_) async => _booking),
    build: () => ConfirmBookingCubit(bookSlot),
    seed: () => ConfirmBookingConfirmed(_booking),
    act: (cubit) => cubit.confirm('svc-1', _start),
    expect: () => const <ConfirmBookingState>[],
    verify: (_) => verifyNever(() => bookSlot(any(), any())),
  );
}
