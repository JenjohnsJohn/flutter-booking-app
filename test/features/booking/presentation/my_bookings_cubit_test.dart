import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/unsent_cancellations.dart';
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
    when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
        .thenAnswer((_) async => UnsentCancellations.none);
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
      'says that the copy is shown because the backend is busy, and still '
      'does after a cancellation',
      setUp: () {
        when(() => getUpcomingBookings()).thenAnswer(
          (_) async =>
              UpcomingBookings(_bookings, savedAt: savedAt, backendBusy: true),
        );
        when(() => cancelBooking(any()))
            .thenAnswer((_) async => CancelOutcome.waitingForConnection);
      },
      build: build,
      act: (cubit) async {
        await cubit.load();
        await cubit.cancel(_wash);
      },
      skip: 1,
      expect: () => [
        MyBookingsLoaded(_bookings, savedAt: savedAt, backendBusy: true),
        MyBookingsLoaded(
          _bookings,
          savedAt: savedAt,
          backendBusy: true,
          cancellingId: 'bkg-1',
        ),
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          savedAt: savedAt,
          backendBusy: true,
        ),
      ],
    );

    for (final (problem, error) in <(CancelProblem, BookingException)>[
      (CancelProblem.tooLate, const CancellationTooLateException()),
      (CancelProblem.failed, const BookingException('failed')),
    ]) {
      blocTest<MyBookingsCubit, MyBookingsState>(
        'a cancellation that fails ($problem) leaves "busy" as it was',
        setUp: () => when(() => cancelBooking(any())).thenThrow(error),
        build: build,
        seed: () =>
            MyBookingsLoaded(_bookings, savedAt: savedAt, backendBusy: true),
        act: (cubit) => cubit.cancel(_wash),
        skip: 1,
        expect: () => [
          MyBookingsLoaded(
            _bookings,
            savedAt: savedAt,
            backendBusy: true,
            cancelProblem: problem,
          ),
        ],
      );
    }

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
        when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
            .thenAnswer((_) async => const UnsentCancellations(2)),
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

  group('a list that changed since the row was tapped', () {
    // The same booking after it was moved on another device.
    final washMoved = Booking(
      id: 'bkg-1',
      serviceId: 'svc-1',
      start: DateTime(2026, 12, 11, 9),
    );
    final moved = [
      _bookings[1],
      UpcomingBooking(booking: washMoved, serviceName: 'Wash'),
    ];

    blocTest<MyBookingsCubit, MyBookingsState>(
      'cancels the booking as the list has it now, not as it was handed in',
      build: build,
      seed: () => MyBookingsLoaded(moved),
      act: (cubit) => cubit.cancel(_wash),
      expect: () => [
        MyBookingsLoaded(moved, cancellingId: 'bkg-1'),
        MyBookingsLoaded([_bookings[1]]),
      ],
      verify: (_) {
        // The use case judges the start, so it has to get the real one.
        verify(() => cancelBooking(washMoved)).called(1);
        verifyNever(() => cancelBooking(_wash));
      },
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'says "too late" for the start the booking has now',
      setUp: () =>
          when(() => cancelBooking(washMoved))
              .thenThrow(const CancellationTooLateException()),
      build: build,
      seed: () => MyBookingsLoaded(moved),
      act: (cubit) => cubit.cancel(_wash),
      expect: () => [
        MyBookingsLoaded(moved, cancellingId: 'bkg-1'),
        MyBookingsLoaded(moved, cancelProblem: CancelProblem.tooLate),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'does nothing for a booking that left the list',
      build: build,
      seed: () => MyBookingsLoaded([_bookings[1]], unsentCancellations: 1),
      act: (cubit) => cubit.cancel(_wash),
      expect: () => const <MyBookingsState>[],
      verify: (_) => verifyNever(() => cancelBooking(any())),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'does nothing when no booking is left',
      build: build,
      seed: () => const MyBookingsLoaded([]),
      act: (cubit) => cubit.cancel(_wash),
      expect: () => const <MyBookingsState>[],
      verify: (_) => verifyNever(() => cancelBooking(any())),
    );
  });

  blocTest<MyBookingsCubit, MyBookingsState>(
    'ignores a cancellation before the list is loaded',
    build: build,
    act: (cubit) => cubit.cancel(_wash),
    expect: () => const <MyBookingsState>[],
    verify: (_) => verifyNever(() => cancelBooking(any())),
  );

  group('load', () {
    test('does not skip the waiting time of a failed cancellation when the '
        'screen is opened', () async {
      final cubit = build();

      await cubit.load();

      verify(() => sendUnsentCancellations()).called(1);
      verifyNever(() => sendUnsentCancellations(retryNow: true));
      await cubit.close();
    });

    test('skips it for a tap on "Try again"', () async {
      final cubit = build();

      await cubit.load(retryNow: true);

      verify(() => sendUnsentCancellations(retryNow: true)).called(1);
      await cubit.close();
    });
  });

  test(
    'two states that differ only in why the copy is shown are not equal',
    () {
      final savedAt = DateTime(2026, 12, 7, 18, 5);

      expect(
        MyBookingsLoaded(_bookings, savedAt: savedAt, backendBusy: true),
        isNot(MyBookingsLoaded(_bookings, savedAt: savedAt)),
      );
      expect(
        UpcomingBookings(_bookings, savedAt: savedAt, backendBusy: true),
        isNot(UpcomingBookings(_bookings, savedAt: savedAt)),
      );
    },
  );

  group('cancellations that wait for a busy backend', () {
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    void stillWaiting(int count, {bool busy = false}) => when(
      () => sendUnsentCancellations(retryNow: any(named: 'retryNow')),
    ).thenAnswer((_) async => UnsentCancellations(count, backendBusy: busy));

    void outcome(CancelOutcome outcome) =>
        when(() => cancelBooking(any())).thenAnswer((_) async => outcome);

    void bookingsAre({required bool busy}) =>
        when(() => getUpcomingBookings()).thenAnswer(
          (_) async => busy
              ? UpcomingBookings(_bookings, savedAt: savedAt, backendBusy: true)
              : UpcomingBookings(_bookings),
        );

    Future<void> delivered() => Future<void>.delayed(Duration.zero);

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a cancellation the backend had no time for says so, on a list that '
      'is not a copy',
      setUp: () => outcome(CancelOutcome.waitingForBackend),
      build: build,
      seed: () => MyBookingsLoaded(_bookings),
      act: (cubit) => cubit.cancel(_wash),
      expect: () => [
        MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'the newest answer counts: a cancellation that did not get out says '
      'it is the connection now',
      setUp: () => outcome(CancelOutcome.waitingForConnection),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) => cubit.cancel(_wash),
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
          cancellingId: 'bkg-1',
        ),
        MyBookingsLoaded([_bookings[1]], unsentCancellations: 2),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a cancellation that went through leaves the others as they were',
      setUp: () => outcome(CancelOutcome.confirmed),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) => cubit.cancel(_wash),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
      ],
    );

    for (final (problem, error) in <(CancelProblem, BookingException)>[
      (CancelProblem.tooLate, const CancellationTooLateException()),
      (CancelProblem.failed, const BookingException('failed')),
    ]) {
      blocTest<MyBookingsCubit, MyBookingsState>(
        'a cancellation that fails ($problem) leaves it as it was',
        setUp: () => when(() => cancelBooking(any())).thenThrow(error),
        build: build,
        seed: () => MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
        act: (cubit) => cubit.cancel(_wash),
        skip: 1,
        expect: () => [
          MyBookingsLoaded(
            _bookings,
            unsentCancellations: 1,
            unsentBackendBusy: true,
            cancelProblem: problem,
          ),
        ],
      );
    }

    blocTest<MyBookingsCubit, MyBookingsState>(
      'loading says it when the bookings are a copy because of a busy '
      'backend and something waits',
      setUp: () {
        stillWaiting(2);
        bookingsAre(busy: true);
      },
      build: build,
      act: (cubit) => cubit.load(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 2,
          unsentBackendBusy: true,
          savedAt: savedAt,
          backendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'loading does not say it when nothing waits',
      setUp: () => bookingsAre(busy: true),
      build: build,
      act: (cubit) => cubit.load(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(_bookings, savedAt: savedAt, backendBusy: true),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'loading takes it back when the backend answered',
      setUp: () => stillWaiting(1),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) => cubit.load(),
      skip: 1,
      expect: () => [MyBookingsLoaded(_bookings, unsentCancellations: 1)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" keeps it while it runs, and afterwards when the backend '
      'is still busy',
      setUp: () => stillWaiting(1, busy: true),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
          isSendingUnsent: true,
        ),
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
      ],
      verify: (_) => verifyNever(() => getUpcomingBookings()),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" that gets nothing through because the backend is busy '
      'now says so, after the note said "online again"',
      setUp: () => stillWaiting(2, busy: true),
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 2),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => [
        // Nobody knows yet: the old sentence stays while it runs.
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 2,
          isSendingUnsent: true,
        ),
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 2,
          unsentBackendBusy: true,
        ),
      ],
      verify: (_) => verifyNever(() => getUpcomingBookings()),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" that gets nothing through because the connection is '
      'gone says so, after the note said "busy"',
      setUp: () => stillWaiting(1),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
        cancelProblem: CancelProblem.tooLate,
      ),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          cancelProblem: CancelProblem.tooLate,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" after which more wait than before goes by its answer '
      'as well',
      // Another screen cancelled one meanwhile; no reload for a number
      // that went up.
      setUp: () => stillWaiting(2, busy: true),
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 1),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 2,
          unsentBackendBusy: true,
        ),
      ],
      verify: (_) => verifyNever(() => getUpcomingBookings()),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" that got one through goes by its own answer when the '
      'reload fails',
      setUp: () {
        stillWaiting(1, busy: true);
        when(() => getUpcomingBookings())
            .thenThrow(const BookingException('boom'));
      },
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 2),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" that got one through goes by the reloaded bookings, not '
      'by its own answer',
      // The reload asked the backend after the cancellations: it answered.
      setUp: () => stillWaiting(1, busy: true),
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 2),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [MyBookingsLoaded(_bookings, unsentCancellations: 1)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'loading goes by the bookings, the newer answer, not by what sending '
      'the cancellations found',
      setUp: () => stillWaiting(1, busy: true),
      build: build,
      act: (cubit) => cubit.load(),
      skip: 1,
      expect: () => [MyBookingsLoaded(_bookings, unsentCancellations: 1)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" that got one through goes by the reloaded bookings',
      setUp: () => stillWaiting(1),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 2,
        unsentBackendBusy: true,
      ),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [MyBookingsLoaded(_bookings, unsentCancellations: 1)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" that got one through and then met a busy backend says so',
      setUp: () {
        stillWaiting(1);
        bookingsAre(busy: true);
      },
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 2),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
          savedAt: savedAt,
          backendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" that got the last one through says nothing any more, '
      'even when the reload fails',
      setUp: () {
        stillWaiting(0);
        when(() => getUpcomingBookings())
            .thenThrow(const BookingException('failed'));
      },
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [MyBookingsLoaded(_bookings)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a number that goes up while the list is on screen keeps it',
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) async {
        unsentChanges.add(2);
        await delivered();
      },
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 2,
          unsentBackendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a number that goes down keeps it until the reload, which decides',
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 2,
        unsentBackendBusy: true,
      ),
      act: (cubit) async {
        unsentChanges.add(1);
        await delivered();
      },
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
        MyBookingsLoaded(_bookings, unsentCancellations: 1),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a number that goes down to nothing takes it back at once',
      setUp: () => bookingsAre(busy: true),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) async {
        unsentChanges.add(0);
        await delivered();
      },
      expect: () => [
        MyBookingsLoaded(_bookings),
        // The reload met the busy backend; nothing waits, nothing to say.
        MyBookingsLoaded(_bookings, savedAt: savedAt, backendBusy: true),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a reload after a number that went down says it when the backend is '
      'busy now',
      setUp: () => bookingsAre(busy: true),
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 2),
      act: (cubit) async {
        unsentChanges.add(1);
        await delivered();
      },
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
          savedAt: savedAt,
          backendBusy: true,
        ),
      ],
    );

    test('two states that differ only in it are not equal', () {
      expect(
        MyBookingsLoaded(_bookings, unsentCancellations: 1),
        isNot(
          MyBookingsLoaded(
            _bookings,
            unsentCancellations: 1,
            unsentBackendBusy: true,
          ),
        ),
      );
    });
  });

  group('sendUnsent', () {
    void stillWaiting(int count, {bool busy = false}) => when(
      () => sendUnsentCancellations(retryNow: any(named: 'retryNow')),
    ).thenAnswer((_) async => UnsentCancellations(count, backendBusy: busy));

    blocTest<MyBookingsCubit, MyBookingsState>(
      'only takes the flag back when nothing got through',
      setUp: () => stillWaiting(2),
      build: build,
      seed: () => MyBookingsLoaded(
        [_bookings[1]],
        unsentCancellations: 2,
        cancelProblem: CancelProblem.tooLate,
      ),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 2,
          cancelProblem: CancelProblem.tooLate,
          isSendingUnsent: true,
        ),
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 2,
          cancelProblem: CancelProblem.tooLate,
        ),
      ],
      verify: (_) {
        // A tap is a reason to try what is not due yet.
        verify(() => sendUnsentCancellations(retryNow: true)).called(1);
        verifyNever(() => getUpcomingBookings());
      },
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'leaves "busy" as it was when nothing got through',
      setUp: () => stillWaiting(1),
      build: build,
      seed: () => MyBookingsLoaded(
        [_bookings[1]],
        unsentCancellations: 1,
        savedAt: DateTime(2026, 12, 7, 18, 5),
        backendBusy: true,
      ),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          savedAt: DateTime(2026, 12, 7, 18, 5),
          backendBusy: true,
          isSendingUnsent: true,
        ),
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          savedAt: DateTime(2026, 12, 7, 18, 5),
          backendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'takes "busy" from the copy the reload returns when fewer are waiting',
      setUp: () {
        stillWaiting(0);
        when(() => getUpcomingBookings()).thenAnswer(
          (_) async => UpcomingBookings(
            _bookings,
            savedAt: DateTime(2026, 12, 7, 18, 5),
            backendBusy: true,
          ),
        );
      },
      build: build,
      seed: () => MyBookingsLoaded(
        [_bookings[1]],
        unsentCancellations: 1,
        savedAt: DateTime(2026, 12, 7, 9),
      ),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          savedAt: DateTime(2026, 12, 7, 18, 5),
          backendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'loads the bookings again when fewer are waiting, without a progress '
      'indicator',
      setUp: () => stillWaiting(0),
      build: build,
      seed: () => MyBookingsLoaded([_bookings[1]], unsentCancellations: 1),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          isSendingUnsent: true,
        ),
        MyBookingsLoaded(_bookings),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'keeps the list and shows the new number when that reload fails',
      setUp: () {
        stillWaiting(1);
        when(() => getUpcomingBookings())
            .thenThrow(const BookingException('boom'));
      },
      build: build,
      seed: () => MyBookingsLoaded([_bookings[1]], unsentCancellations: 3),
      act: (cubit) => cubit.sendUnsent(),
      skip: 1,
      expect: () => [
        MyBookingsLoaded([_bookings[1]], unsentCancellations: 1),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'does nothing when nothing is waiting',
      build: build,
      seed: () => MyBookingsLoaded(_bookings),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => const <MyBookingsState>[],
      verify: (_) => verifyNever(
        () => sendUnsentCancellations(retryNow: any(named: 'retryNow')),
      ),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'does nothing while a booking is being cancelled',
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        cancellingId: 'bkg-1',
      ),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => const <MyBookingsState>[],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'does nothing before the list is loaded',
      build: build,
      act: (cubit) => cubit.sendUnsent(),
      expect: () => const <MyBookingsState>[],
    );

    test('while it runs, a second tap, a cancellation and the numbers of '
        'the outbox are ignored', () async {
      final sent = Completer<UnsentCancellations>();
      when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
          .thenAnswer((_) => sent.future);
      final cubit = build()
        ..emit(MyBookingsLoaded(_bookings, unsentCancellations: 2));
      final states = <MyBookingsState>[];
      final subscription = cubit.stream.listen(states.add);

      final sending = cubit.sendUnsent();
      await cubit.sendUnsent();
      await cubit.cancel(_wash);
      // What the outbox says while the requests are on their way.
      unsentChanges.add(1);
      await Future<void>.delayed(Duration.zero);
      sent.complete(const UnsentCancellations(2));
      await sending;
      await Future<void>.delayed(Duration.zero);

      expect(states, [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 2,
          isSendingUnsent: true,
        ),
        MyBookingsLoaded(_bookings, unsentCancellations: 2),
      ]);
      verify(() => sendUnsentCancellations(retryNow: true)).called(1);
      verifyNever(() => cancelBooking(any()));
      await subscription.cancel();
      await cubit.close();
    });

    test('leaves the screen to a load that was started meanwhile', () async {
      final sent = Completer<UnsentCancellations>();
      when(() => sendUnsentCancellations(retryNow: true))
          .thenAnswer((_) => sent.future);
      final cubit = build()
        ..emit(MyBookingsLoaded([_bookings[1]], unsentCancellations: 1));

      final sending = cubit.sendUnsent();
      await cubit.load();
      sent.complete(UnsentCancellations.none);
      await sending;

      // The list of the load, not one put together from the older state.
      expect(cubit.state, MyBookingsLoaded(_bookings));
      verify(() => getUpcomingBookings()).called(1);
      await cubit.close();
    });
  });

  group('when cancellations are sent while the list is on screen', () {
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    /// Lets the cubit hear what was added to [unsentChanges].
    Future<void> delivered() => Future<void>.delayed(Duration.zero);

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a number that goes up changes only the number',
      build: build,
      seed: () => MyBookingsLoaded(
        [_bookings[1]],
        unsentCancellations: 1,
        savedAt: savedAt,
        cancelProblem: CancelProblem.failed,
      ),
      act: (cubit) async {
        unsentChanges.add(2);
        await delivered();
      },
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 2,
          savedAt: savedAt,
          cancelProblem: CancelProblem.failed,
        ),
      ],
      verify: (_) => verifyNever(() => getUpcomingBookings()),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a number that goes down is followed by the bookings as they are now, '
      'so a cancellation that was given up brings its booking back',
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
      },
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          savedAt: savedAt,
          cancelProblem: CancelProblem.failed,
        ),
        // No progress indicator in between, and the list is current again.
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          cancelProblem: CancelProblem.failed,
        ),
      ],
      verify: (_) => verify(() => getUpcomingBookings()).called(1),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a number that changes leaves "busy" as it was, and the reload says '
      'why its copy is shown',
      setUp: () => when(() => getUpcomingBookings()).thenAnswer(
        (_) async => UpcomingBookings([_bookings[0]], savedAt: savedAt),
      ),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 2,
        savedAt: savedAt,
        backendBusy: true,
      ),
      act: (cubit) async {
        unsentChanges.add(1);
        await delivered();
      },
      expect: () => [
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          savedAt: savedAt,
          backendBusy: true,
        ),
        // The reload could not reach the backend: no connection now.
        MyBookingsLoaded(
          [_bookings[0]],
          unsentCancellations: 1,
          savedAt: savedAt,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'the reload takes "busy" from the copy it gets',
      setUp: () => when(() => getUpcomingBookings()).thenAnswer(
        (_) async => UpcomingBookings(
          [_bookings[0]],
          savedAt: savedAt,
          backendBusy: true,
        ),
      ),
      build: build,
      seed: () =>
          MyBookingsLoaded(_bookings, unsentCancellations: 1, savedAt: savedAt),
      act: (cubit) async {
        unsentChanges.add(0);
        await delivered();
      },
      skip: 1,
      expect: () => [
        MyBookingsLoaded([_bookings[0]], savedAt: savedAt, backendBusy: true),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'keeps saying that the list is a copy when the reload returns one',
      setUp: () => when(() => getUpcomingBookings()).thenAnswer(
        (_) async => UpcomingBookings([_bookings[0]], savedAt: savedAt),
      ),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        savedAt: DateTime(2026, 12, 7, 9),
      ),
      act: (cubit) async {
        unsentChanges.add(0);
        await delivered();
      },
      skip: 1,
      expect: () => [
        MyBookingsLoaded([_bookings[0]], savedAt: savedAt),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'keeps the list when the reload fails',
      setUp: () =>
          when(() => getUpcomingBookings())
              .thenThrow(const BookingException('boom')),
      build: build,
      seed: () => MyBookingsLoaded([_bookings[1]], unsentCancellations: 1),
      act: (cubit) async {
        unsentChanges.add(0);
        await delivered();
      },
      expect: () => [
        MyBookingsLoaded([_bookings[1]]),
      ],
    );

    test('drops the reloaded list when a booking was cancelled while the '
        'request was out', () async {
      final reloaded = Completer<UpcomingBookings>();
      when(() => getUpcomingBookings()).thenAnswer((_) => reloaded.future);
      final cubit = build()
        ..emit(MyBookingsLoaded(_bookings, unsentCancellations: 1));
      final states = <MyBookingsState>[];
      final subscription = cubit.stream.listen(states.add);

      unsentChanges.add(0);
      await delivered();
      await cubit.cancel(_wash);
      // The answer is from before the cancellation and still has the wash.
      reloaded.complete(UpcomingBookings(_bookings));
      await delivered();

      expect(states, [
        MyBookingsLoaded(_bookings),
        MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
        MyBookingsLoaded([_bookings[1]]),
      ]);
      await subscription.cancel();
      await cubit.close();
    });

    test('a reload that returns after the page was closed is dropped '
        'quietly', () async {
      final reloaded = Completer<UpcomingBookings>();
      when(() => getUpcomingBookings()).thenAnswer((_) => reloaded.future);
      final cubit = build()
        ..emit(MyBookingsLoaded(_bookings, unsentCancellations: 1));

      unsentChanges.add(0);
      await delivered();
      await cubit.close();
      reloaded.complete(UpcomingBookings(_bookings));

      await expectLater(delivered(), completes);
    });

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
