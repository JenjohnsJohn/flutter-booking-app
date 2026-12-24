import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/slots_snapshot.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/entities/upcoming_booking.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/get_available_slots.dart';
import 'package:booking_app/features/booking/domain/usecases/get_upcoming_bookings.dart';
import 'package:booking_app/features/booking/domain/usecases/reschedule_booking.dart';
import 'package:booking_app/features/booking/presentation/cubit/reschedule_booking_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetUpcomingBookings extends Mock implements GetUpcomingBookings {}

class _MockGetAvailableSlots extends Mock implements GetAvailableSlots {}

class _MockRescheduleBooking extends Mock implements RescheduleBooking {}

final _wash = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 9, 10),
);
final _upcoming = UpcomingBooking(booking: _wash, serviceName: 'Wash');
final _other = UpcomingBooking(
  booking: Booking(
    id: 'bkg-2',
    serviceId: 'svc-2',
    start: DateTime(2026, 12, 10, 14),
  ),
);
final _eleven = TimeSlot(start: DateTime(2026, 12, 9, 11));
final _noon = TimeSlot(start: DateTime(2026, 12, 9, 12));
final _slots = [_eleven, _noon];
final _moved = Booking(id: 'bkg-1', serviceId: 'svc-1', start: _eleven.start);

RescheduleBookingReady _ready({
  List<TimeSlot>? slots,
  DateTime? slotsSavedAt,
  bool slotsBackendBusy = false,
  DateTime? movingTo,
  RescheduleProblem? problem,
}) => RescheduleBookingReady(
  upcoming: _upcoming,
  slots: slots ?? _slots,
  slotsSavedAt: slotsSavedAt,
  slotsBackendBusy: slotsBackendBusy,
  movingTo: movingTo,
  problem: problem,
);

void main() {
  late _MockGetUpcomingBookings getUpcomingBookings;
  late _MockGetAvailableSlots getAvailableSlots;
  late _MockRescheduleBooking rescheduleBooking;

  RescheduleBookingCubit build() => RescheduleBookingCubit(
    getUpcomingBookings,
    getAvailableSlots,
    rescheduleBooking,
  );

  setUpAll(() {
    registerFallbackValue(_wash);
    registerFallbackValue(_eleven.start);
  });

  setUp(() {
    getUpcomingBookings = _MockGetUpcomingBookings();
    getAvailableSlots = _MockGetAvailableSlots();
    rescheduleBooking = _MockRescheduleBooking();
    when(() => getUpcomingBookings())
        .thenAnswer((_) async => UpcomingBookings([_other, _upcoming]));
    when(() => getAvailableSlots('svc-1'))
        .thenAnswer((_) async => SlotsSnapshot(_slots));
    when(() => rescheduleBooking(any(), any())).thenAnswer((_) async => _moved);
  });

  test('starts in the loading state', () {
    expect(build().state, const RescheduleBookingLoading());
  });

  group('loading', () {
    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'emits the booking with the free times of its service',
      build: build,
      act: (cubit) => cubit.load('bkg-1'),
      expect: () => [const RescheduleBookingLoading(), _ready()],
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'says so when there is no upcoming booking with the id',
      build: build,
      act: (cubit) => cubit.load('bkg-9'),
      expect: () => [
        const RescheduleBookingLoading(),
        const RescheduleBookingNotFound(),
      ],
      verify: (_) => verifyNever(() => getAvailableSlots(any())),
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'emits a failure when the bookings cannot be loaded, and recovers',
      setUp: () {
        var calls = 0;
        when(() => getUpcomingBookings()).thenAnswer((_) async {
          if (calls++ == 0) throw const BookingException('offline');
          return UpcomingBookings([_upcoming]);
        });
      },
      build: build,
      act: (cubit) async {
        await cubit.load('bkg-1');
        await cubit.load('bkg-1');
      },
      expect: () => [
        const RescheduleBookingLoading(),
        const RescheduleBookingLoadFailure(),
        const RescheduleBookingLoading(),
        _ready(),
      ],
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'passes on from when the times are when there was no connection',
      setUp: () => when(() => getAvailableSlots('svc-1')).thenAnswer(
        (_) async =>
            SlotsSnapshot(_slots, savedAt: DateTime(2026, 12, 7, 18, 5)),
      ),
      build: build,
      act: (cubit) => cubit.load('bkg-1'),
      expect: () => [
        const RescheduleBookingLoading(),
        _ready(slotsSavedAt: DateTime(2026, 12, 7, 18, 5)),
      ],
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'keeps that date while a move runs and after one that failed',
      setUp: () {
        when(() => getAvailableSlots('svc-1')).thenAnswer(
          (_) async =>
              SlotsSnapshot(_slots, savedAt: DateTime(2026, 12, 7, 18, 5)),
        );
        when(() => rescheduleBooking(any(), any()))
            .thenThrow(const BookingException('offline'));
      },
      build: build,
      act: (cubit) async {
        await cubit.load('bkg-1');
        await cubit.reschedule(_eleven);
      },
      skip: 2,
      expect: () => [
        _ready(
          slotsSavedAt: DateTime(2026, 12, 7, 18, 5),
          movingTo: _eleven.start,
        ),
        _ready(
          slotsSavedAt: DateTime(2026, 12, 7, 18, 5),
          problem: RescheduleProblem.failed,
        ),
      ],
    );

    group('when the times are a copy because the backend is busy', () {
      final savedAt = DateTime(2026, 12, 7, 18, 5);

      setUp(
        () => when(() => getAvailableSlots('svc-1')).thenAnswer(
          (_) async =>
              SlotsSnapshot(_slots, savedAt: savedAt, backendBusy: true),
        ),
      );

      blocTest<RescheduleBookingCubit, RescheduleBookingState>(
        'passes that on',
        build: build,
        act: (cubit) => cubit.load('bkg-1'),
        expect: () => [
          const RescheduleBookingLoading(),
          _ready(slotsSavedAt: savedAt, slotsBackendBusy: true),
        ],
      );

      blocTest<RescheduleBookingCubit, RescheduleBookingState>(
        'keeps it while a move runs and after one that failed',
        setUp: () =>
            when(() => rescheduleBooking(any(), any()))
                .thenThrow(const BookingException('busy')),
        build: build,
        act: (cubit) async {
          await cubit.load('bkg-1');
          await cubit.reschedule(_eleven);
        },
        skip: 2,
        expect: () => [
          _ready(
            slotsSavedAt: savedAt,
            slotsBackendBusy: true,
            movingTo: _eleven.start,
          ),
          _ready(
            slotsSavedAt: savedAt,
            slotsBackendBusy: true,
            problem: RescheduleProblem.failed,
          ),
        ],
      );

      blocTest<RescheduleBookingCubit, RescheduleBookingState>(
        'keeps it when the chosen time turned out to be taken',
        setUp: () =>
            when(() => rescheduleBooking(any(), any()))
                .thenThrow(const SlotUnavailableException()),
        build: build,
        act: (cubit) async {
          await cubit.load('bkg-1');
          await cubit.reschedule(_eleven);
        },
        skip: 3,
        expect: () => [
          _ready(
            slots: [_noon],
            slotsSavedAt: savedAt,
            slotsBackendBusy: true,
            problem: RescheduleProblem.slotUnavailable,
          ),
        ],
      );

      blocTest<RescheduleBookingCubit, RescheduleBookingState>(
        'keeps it when the booking starts too soon to be moved',
        setUp: () =>
            when(() => rescheduleBooking(any(), any()))
                .thenThrow(const RescheduleTooLateException()),
        build: build,
        act: (cubit) async {
          await cubit.load('bkg-1');
          await cubit.reschedule(_eleven);
        },
        skip: 3,
        expect: () => [
          _ready(
            slotsSavedAt: savedAt,
            slotsBackendBusy: true,
            problem: RescheduleProblem.tooLate,
          ),
        ],
      );

      test('two ready states that differ only in the reason are not '
          'equal', () {
        expect(
          _ready(slotsSavedAt: savedAt, slotsBackendBusy: true),
          isNot(_ready(slotsSavedAt: savedAt)),
        );
      });
    });

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'emits a failure when the free times cannot be loaded',
      setUp: () =>
          when(() => getAvailableSlots('svc-1'))
              .thenThrow(const BookingException('offline')),
      build: build,
      act: (cubit) => cubit.load('bkg-1'),
      expect: () => [
        const RescheduleBookingLoading(),
        const RescheduleBookingLoadFailure(),
      ],
    );
  });

  group('moving', () {
    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'marks the chosen time while the request runs, then is done',
      build: build,
      seed: _ready,
      act: (cubit) => cubit.reschedule(_eleven),
      expect: () => [
        _ready(movingTo: _eleven.start),
        RescheduleBookingDone(_moved),
      ],
      verify: (_) =>
          verify(() => rescheduleBooking(_wash, _eleven.start)).called(1),
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'takes a time that is no longer free off the list',
      setUp: () =>
          when(() => rescheduleBooking(any(), any()))
              .thenThrow(const SlotUnavailableException()),
      build: build,
      seed: _ready,
      act: (cubit) => cubit.reschedule(_eleven),
      expect: () => [
        _ready(movingTo: _eleven.start),
        _ready(slots: [_noon], problem: RescheduleProblem.slotUnavailable),
      ],
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'keeps the list and says so when the booking starts too soon',
      setUp: () =>
          when(() => rescheduleBooking(any(), any()))
              .thenThrow(const RescheduleTooLateException()),
      build: build,
      seed: _ready,
      act: (cubit) => cubit.reschedule(_eleven),
      expect: () => [
        _ready(movingTo: _eleven.start),
        _ready(problem: RescheduleProblem.tooLate),
      ],
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'says the booking is gone when it was cancelled elsewhere',
      setUp: () =>
          when(() => rescheduleBooking(any(), any()))
              .thenThrow(const BookingNotFoundException()),
      build: build,
      seed: _ready,
      act: (cubit) => cubit.reschedule(_eleven),
      expect: () => [
        _ready(movingTo: _eleven.start),
        const RescheduleBookingNotFound(),
      ],
    );

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'keeps the list when moving fails, and a second try clears the note',
      setUp: () {
        var calls = 0;
        when(() => rescheduleBooking(any(), any())).thenAnswer((_) async {
          if (calls++ == 0) throw const BookingException('offline');
          return _moved;
        });
      },
      build: build,
      seed: _ready,
      act: (cubit) async {
        await cubit.reschedule(_eleven);
        await cubit.reschedule(_eleven);
      },
      expect: () => [
        _ready(movingTo: _eleven.start),
        _ready(problem: RescheduleProblem.failed),
        _ready(movingTo: _eleven.start),
        RescheduleBookingDone(_moved),
      ],
    );

    test('ignores a second move while one is running', () async {
      final response = Completer<Booking>();
      when(() => rescheduleBooking(any(), any()))
          .thenAnswer((_) => response.future);
      final cubit = build()..emit(_ready());

      final first = cubit.reschedule(_eleven);
      await cubit.reschedule(_noon);
      response.complete(_moved);
      await first;

      verify(() => rescheduleBooking(_wash, _eleven.start)).called(1);
      verifyNever(() => rescheduleBooking(_wash, _noon.start));
      expect(cubit.state, RescheduleBookingDone(_moved));
      await cubit.close();
    });

    blocTest<RescheduleBookingCubit, RescheduleBookingState>(
      'ignores a move before the booking is loaded and after it was moved',
      build: build,
      act: (cubit) async {
        await cubit.reschedule(_eleven);
        cubit.emit(RescheduleBookingDone(_moved));
        await cubit.reschedule(_noon);
      },
      expect: () => [RescheduleBookingDone(_moved)],
      verify: (_) => verifyNever(() => rescheduleBooking(any(), any())),
    );
  });
}
