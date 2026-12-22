import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/upcoming_booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/cancel_booking.dart';
import 'package:booking_app/features/booking/domain/usecases/get_upcoming_bookings.dart';
import 'package:booking_app/features/booking/domain/usecases/send_unsent_cancellations.dart';
import 'package:booking_app/features/booking/domain/usecases/watch_unsent_cancellations.dart';
import 'package:booking_app/features/booking/presentation/cubit/my_bookings_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetUpcomingBookings extends Mock implements GetUpcomingBookings {}

class _MockCancelBooking extends Mock implements CancelBooking {}

class _MockSendUnsentCancellations extends Mock
    implements SendUnsentCancellations {}

class _MockWatchUnsentCancellations extends Mock
    implements WatchUnsentCancellations {}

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
  late _MockSendUnsentCancellations sendUnsentCancellations;
  late _MockWatchUnsentCancellations watchUnsentCancellations;
  late StreamController<int> unsentChanges;

  MyBookingsCubit build() => MyBookingsCubit(
    getUpcomingBookings,
    cancelBooking,
    sendUnsentCancellations,
    watchUnsentCancellations,
  );

  setUpAll(() => registerFallbackValue(_wash));

  setUp(() {
    getUpcomingBookings = _MockGetUpcomingBookings();
    cancelBooking = _MockCancelBooking();
    sendUnsentCancellations = _MockSendUnsentCancellations();
    when(() => getUpcomingBookings())
        .thenAnswer((_) async => UpcomingBookings(_bookings));
    when(() => cancelBooking(any()))
        .thenAnswer((_) async => CancelOutcome.confirmed);
    when(() => sendUnsentCancellations()).thenAnswer((_) async => 0);
    watchUnsentCancellations = _MockWatchUnsentCancellations();
    unsentChanges = StreamController<int>.broadcast();
    addTearDown(unsentChanges.close);
    when(() => watchUnsentCancellations())
        .thenAnswer((_) => unsentChanges.stream);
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

  group('without a connection', () {
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    setUp(() {
      when(
        () => getUpcomingBookings(),
      ).thenAnswer((_) async => UpcomingBookings(_bookings, savedAt: savedAt));
    });

    blocTest<MyBookingsCubit, MyBookingsState>(
      'emits the bookings kept on the device and from when they are',
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const MyBookingsLoading(),
        MyBookingsLoaded(_bookings, savedAt: savedAt),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'still says so after a cancellation',
      setUp: () =>
          when(() => cancelBooking(any()))
              .thenAnswer((_) async => CancelOutcome.waitingForConnection),
      build: build,
      act: (cubit) async {
        await cubit.load();
        await cubit.cancel(_wash);
      },
      skip: 2,
      expect: () => [
        MyBookingsLoaded(_bookings, savedAt: savedAt, cancellingId: 'bkg-1'),
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          savedAt: savedAt,
        ),
      ],
    );
  });

  blocTest<MyBookingsCubit, MyBookingsState>(
    'sends unsent cancellations before it loads, and says how many are left',
    setUp: () =>
        when(() => sendUnsentCancellations()).thenAnswer((_) async => 2),
    build: build,
    act: (cubit) => cubit.load(),
    expect: () => [
      const MyBookingsLoading(),
      MyBookingsLoaded(_bookings, unsentCancellations: 2),
    ],
    verify: (_) => verifyInOrder([
      () => sendUnsentCancellations(),
      () => getUpcomingBookings(),
    ]),
  );

  blocTest<MyBookingsCubit, MyBookingsState>(
    'emits a failure when loading fails, and recovers on the next load',
    setUp: () {
      var calls = 0;
      when(() => getUpcomingBookings()).thenAnswer((_) async {
        if (calls++ == 0) throw const BookingException('offline');
        return UpcomingBookings(_bookings);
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
    'takes a booking off the list and counts it when the cancellation waits '
    'for a connection',
    setUp: () =>
        when(() => cancelBooking(any()))
            .thenAnswer((_) async => CancelOutcome.waitingForConnection),
    build: build,
    seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 1),
    act: (cubit) async {
      await cubit.cancel(_wash);
      await cubit.cancel(_valet);
    },
    expect: () => [
      MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        cancellingId: 'bkg-1',
      ),
      MyBookingsLoaded([_bookings[1]], unsentCancellations: 2),
      MyBookingsLoaded(
        [_bookings[1]],
        unsentCancellations: 2,
        cancellingId: 'bkg-2',
      ),
      const MyBookingsLoaded([], unsentCancellations: 3),
    ],
  );

  blocTest<MyBookingsCubit, MyBookingsState>(
    'keeps the count of unsent cancellations when another one fails',
    setUp: () =>
        when(() => cancelBooking(any()))
            .thenThrow(const CancellationTooLateException()),
    build: build,
    seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 1),
    act: (cubit) => cubit.cancel(_wash),
    expect: () => [
      MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        cancellingId: 'bkg-1',
      ),
      MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        cancelProblem: CancelProblem.tooLate,
      ),
    ],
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
        if (calls++ == 0) throw const BookingException('store is full');
        return CancelOutcome.confirmed;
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
    final response = Completer<CancelOutcome>();
    when(() => cancelBooking(any())).thenAnswer((_) => response.future);
    final cubit = build()..emit(MyBookingsLoaded(_bookings));

    final first = cubit.cancel(_wash);
    await cubit.cancel(_valet);
    response.complete(CancelOutcome.confirmed);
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

  group('when cancellations are sent while the list is on screen', () {
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    /// Lets the cubit hear what was added to [unsentChanges].
    Future<void> delivered() => Future<void>.delayed(Duration.zero);

    blocTest<MyBookingsCubit, MyBookingsState>(
      'the number follows the outbox and nothing else changes',
      build: build,
      seed: () => MyBookingsLoaded(
        [_bookings[1]],
        unsentCancellations: 2,
        savedAt: savedAt,
        cancelProblem: CancelProblem.failed,
      ),
      act: (cubit) async {
        unsentChanges.add(1);
        await delivered();
        unsentChanges.add(0);
        await delivered();
      },
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          savedAt: savedAt,
          cancelProblem: CancelProblem.failed,
        ),
        MyBookingsLoaded(
          [_bookings[1]],
          savedAt: savedAt,
          cancelProblem: CancelProblem.failed,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'the same number again changes nothing',
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 1),
      act: (cubit) async {
        unsentChanges.add(1);
        await delivered();
      },
      expect: () => const <MyBookingsState>[],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a number that arrives before the list is loaded is left to load',
      build: build,
      act: (cubit) async {
        unsentChanges.add(3);
        await delivered();
      },
      expect: () => const <MyBookingsState>[],
    );

    test('a cancellation that goes through at once never shows as unsent, '
        'although the outbox held it for a moment', () async {
      final response = Completer<CancelOutcome>();
      when(() => cancelBooking(any())).thenAnswer((_) => response.future);
      final cubit = build()..emit(MyBookingsLoaded(_bookings));
      final states = <MyBookingsState>[];
      final subscription = cubit.stream.listen(states.add);

      final cancelled = cubit.cancel(_wash);
      // What the outbox says while the request is on its way, and after.
      unsentChanges.add(1);
      await delivered();
      unsentChanges.add(0);
      await delivered();
      response.complete(CancelOutcome.confirmed);
      await cancelled;
      await delivered();

      expect(states, [
        MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
        MyBookingsLoaded([_bookings[1]]),
      ]);
      await subscription.cancel();
      await cubit.close();
    });

    test('stops listening when it is closed', () async {
      final cubit = build();
      expect(unsentChanges.hasListener, isTrue);

      await cubit.close();

      expect(unsentChanges.hasListener, isFalse);
    });
  });
}
