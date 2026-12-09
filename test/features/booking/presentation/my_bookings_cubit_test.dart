import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/upcoming_booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/cancel_booking.dart';
import 'package:booking_app/features/booking/domain/usecases/get_upcoming_bookings.dart';
import 'package:booking_app/features/booking/presentation/cubit/my_bookings_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetUpcomingBookings extends Mock implements GetUpcomingBookings {}

class _MockCancelBooking extends Mock implements CancelBooking {}

final _wash = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 9, 10),
);
final _valet = Booking(
  id: 'bkg-2',
  serviceId: 'svc-2',
  start: DateTime(2026, 12, 10, 14),
);
final _bookings = [
  UpcomingBooking(booking: _wash, serviceName: 'Wash'),
  UpcomingBooking(booking: _valet, serviceName: 'Full valet'),
];

void main() {
  late _MockGetUpcomingBookings getUpcomingBookings;
  late _MockCancelBooking cancelBooking;

  MyBookingsCubit build() =>
      MyBookingsCubit(getUpcomingBookings, cancelBooking);

  setUpAll(() => registerFallbackValue(_wash));

  setUp(() {
    getUpcomingBookings = _MockGetUpcomingBookings();
    cancelBooking = _MockCancelBooking();
    when(() => getUpcomingBookings()).thenAnswer((_) async => _bookings);
    when(() => cancelBooking(any())).thenAnswer((_) async {});
  });

  test('starts in the loading state', () {
    expect(build().state, const MyBookingsLoading());
  });

  blocTest<MyBookingsCubit, MyBookingsState>(
    'emits the upcoming bookings',
    build: build,
    act: (cubit) => cubit.load(),
    expect: () => [const MyBookingsLoading(), MyBookingsLoaded(_bookings)],
  );

  blocTest<MyBookingsCubit, MyBookingsState>(
    'emits a failure when loading fails, and recovers on the next load',
    setUp: () {
      var calls = 0;
      when(() => getUpcomingBookings()).thenAnswer((_) async {
        if (calls++ == 0) throw const BookingException('offline');
        return _bookings;
      });
    },
    build: build,
    act: (cubit) async {
      await cubit.load();
      await cubit.load();
    },
    expect: () => [
      const MyBookingsLoading(),
      const MyBookingsFailure(),
      const MyBookingsLoading(),
      MyBookingsLoaded(_bookings),
    ],
  );

  blocTest<MyBookingsCubit, MyBookingsState>(
    'marks a booking while it is cancelled, then takes it off the list',
    build: build,
    seed: () => MyBookingsLoaded(_bookings),
    act: (cubit) => cubit.cancel(_wash),
    expect: () => [
      MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
      MyBookingsLoaded([_bookings[1]]),
    ],
    verify: (_) => verify(() => cancelBooking(_wash)).called(1),
  );

  blocTest<MyBookingsCubit, MyBookingsState>(
    'keeps the list and says so when it is too late to cancel',
    setUp: () =>
        when(() => cancelBooking(any()))
            .thenThrow(const CancellationTooLateException()),
    build: build,
    seed: () => MyBookingsLoaded(_bookings),
    act: (cubit) => cubit.cancel(_wash),
    expect: () => [
      MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
      MyBookingsLoaded(_bookings, cancelProblem: CancelProblem.tooLate),
    ],
  );

  blocTest<MyBookingsCubit, MyBookingsState>(
    'keeps the list when cancelling fails, and a second try clears the note',
    setUp: () {
      var calls = 0;
      when(() => cancelBooking(any())).thenAnswer((_) async {
        if (calls++ == 0) throw const BookingException('offline');
      });
    },
    build: build,
    seed: () => MyBookingsLoaded(_bookings),
    act: (cubit) async {
      await cubit.cancel(_wash);
      await cubit.cancel(_wash);
    },
    expect: () => [
      MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
      MyBookingsLoaded(_bookings, cancelProblem: CancelProblem.failed),
      MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
      MyBookingsLoaded([_bookings[1]]),
    ],
  );

  test('ignores a second cancellation while one is running', () async {
    final response = Completer<void>();
    when(() => cancelBooking(any())).thenAnswer((_) => response.future);
    final cubit = build()..emit(MyBookingsLoaded(_bookings));

    final first = cubit.cancel(_wash);
    await cubit.cancel(_valet);
    response.complete();
    await first;

    verify(() => cancelBooking(_wash)).called(1);
    verifyNever(() => cancelBooking(_valet));
    expect(cubit.state, MyBookingsLoaded([_bookings[1]]));
    await cubit.close();
  });

  blocTest<MyBookingsCubit, MyBookingsState>(
    'ignores a cancellation before the list is loaded',
    build: build,
    act: (cubit) => cubit.cancel(_wash),
    expect: () => const <MyBookingsState>[],
    verify: (_) => verifyNever(() => cancelBooking(any())),
  );
}
