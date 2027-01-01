import 'dart:async';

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

// A cancellation sends the ones that waited before it in the same
// attempt. What the outbox says meanwhile decides the number that is
// shown afterwards.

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
final _polish = Booking(
  id: 'bkg-3',
  serviceId: 'svc-3',
  start: DateTime(2026, 12, 11, 9),
);
final _washRow = UpcomingBooking(booking: _wash, serviceName: 'Wash');
final _valetRow = UpcomingBooking(booking: _valet, serviceName: 'Full valet');
final _polishRow = UpcomingBooking(booking: _polish, serviceName: 'Polish');

/// What is on screen at the start: the cancellation of the polish waits.
final _shown = [_washRow, _valetRow];

void main() {
  late _MockGetUpcomingBookings getUpcomingBookings;
  late _MockCancelBooking cancelBooking;
  late _MockSendUnsentCancellations sendUnsentCancellations;
  late _MockWatchUnsentCancellations watchUnsentCancellations;
  late StreamController<int> unsentChanges;
  late Completer<CancelOutcome> answer;
  late List<MyBookingsState> states;

  Future<void> delivered() => Future<void>.delayed(Duration.zero);

  /// A cubit with [seed] on screen whose states are collected in [states].
  MyBookingsCubit build(MyBookingsLoaded seed) {
    final cubit = MyBookingsCubit(
      getUpcomingBookings,
      cancelBooking,
      sendUnsentCancellations,
      watchUnsentCancellations,
    )..emit(seed);
    final subscription = cubit.stream.listen(states.add);
    addTearDown(() async {
      await subscription.cancel();
      await cubit.close();
    });
    return cubit;
  }

  /// Cancels the wash. While the request is on its way the outbox tells
  /// [told], one number after the other; then the cancellation answers
  /// with [outcome].
  Future<void> cancelWash(
    MyBookingsCubit cubit, {
    required List<int> told,
    required CancelOutcome outcome,
  }) async {
    final cancelled = cubit.cancel(_wash);
    for (final count in told) {
      unsentChanges.add(count);
      await delivered();
    }
    answer.complete(outcome);
    await cancelled;
    await delivered();
  }

  void backendLists(List<UpcomingBooking> bookings, {DateTime? savedAt}) {
    when(() => getUpcomingBookings())
        .thenAnswer((_) async => UpcomingBookings(bookings, savedAt: savedAt));
  }

  setUpAll(() => registerFallbackValue(_wash));

  setUp(() {
    getUpcomingBookings = _MockGetUpcomingBookings();
    cancelBooking = _MockCancelBooking();
    sendUnsentCancellations = _MockSendUnsentCancellations();
    watchUnsentCancellations = _MockWatchUnsentCancellations();
    unsentChanges = StreamController<int>.broadcast();
    addTearDown(unsentChanges.close);
    answer = Completer<CancelOutcome>();
    states = [];
    when(() => watchUnsentCancellations())
        .thenAnswer((_) => unsentChanges.stream);
    when(() => cancelBooking(any())).thenAnswer((_) => answer.future);
    when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
        .thenAnswer((_) async => UnsentCancellations.none);
    backendLists([_valetRow]);
  });

  group('one that waited is given up while a booking is cancelled', () {
    test('the number is what the outbox has, not one more than '
        'before', () async {
      backendLists([_valetRow, _polishRow]);
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      // The wash is kept (2), the polish is given up (1), the wash waits.
      await cancelWash(
        cubit,
        told: [2, 1],
        outcome: CancelOutcome.waitingForConnection,
      );

      expect(states.take(2), [
        MyBookingsLoaded(_shown, unsentCancellations: 1, cancellingId: 'bkg-1'),
        MyBookingsLoaded([_valetRow], unsentCancellations: 1),
      ]);
    });

    test('its booking comes back without another load', () async {
      backendLists([_valetRow, _polishRow]);
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      await cancelWash(
        cubit,
        told: [2, 1],
        outcome: CancelOutcome.waitingForConnection,
      );

      expect(
        states.last,
        MyBookingsLoaded([_valetRow, _polishRow], unsentCancellations: 1),
      );
      verify(() => getUpcomingBookings()).called(1);
    });

    test('the booking that came back has no note: the attempt inside a '
        'cancellation does not say which one it gave up', () async {
      backendLists([_valetRow, _polishRow]);
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      await cancelWash(
        cubit,
        told: [2, 1],
        outcome: CancelOutcome.waitingForConnection,
      );

      expect((states.last as MyBookingsLoaded).notCancelled, isEmpty);
    });

    test('a busy backend is still what the rest waits for', () async {
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      await cancelWash(
        cubit,
        told: [2, 1],
        outcome: CancelOutcome.waitingForBackend,
      );

      expect(
        states[1],
        MyBookingsLoaded(
          [_valetRow],
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
      );
    });

    test('when the list cannot be loaded again the number is right all '
        'the same', () async {
      when(() => getUpcomingBookings())
          .thenThrow(const BookingException('No connection'));
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      await cancelWash(
        cubit,
        told: [2, 1],
        outcome: CancelOutcome.waitingForConnection,
      );

      expect(states, [
        MyBookingsLoaded(_shown, unsentCancellations: 1, cancellingId: 'bkg-1'),
        MyBookingsLoaded([_valetRow], unsentCancellations: 1),
      ]);
    });
  });

  group('one that waited is sent while a booking is cancelled', () {
    test('both got through: nothing waits', () async {
      final cubit = build(
        MyBookingsLoaded(
          _shown,
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
      );

      await cancelWash(
        cubit,
        told: [2, 1, 0],
        outcome: CancelOutcome.confirmed,
      );

      // Not busy either: nothing is left that a busy backend holds back.
      expect(states[1], MyBookingsLoaded([_valetRow]));
      verify(() => getUpcomingBookings()).called(1);
    });

    test('a copy from the device is replaced by the list of the backend '
        'that answered', () async {
      final savedAt = DateTime(2026, 12, 8, 17);
      final cubit = build(
        MyBookingsLoaded(_shown, unsentCancellations: 1, savedAt: savedAt),
      );

      await cancelWash(
        cubit,
        told: [2, 1, 0],
        outcome: CancelOutcome.confirmed,
      );

      expect(states, [
        MyBookingsLoaded(
          _shown,
          unsentCancellations: 1,
          savedAt: savedAt,
          cancellingId: 'bkg-1',
        ),
        MyBookingsLoaded([_valetRow], savedAt: savedAt),
        MyBookingsLoaded([_valetRow]),
      ]);
    });
  });

  group('the number the outbox told is not used', () {
    test('when it is the one this cancellation would give anyway: no '
        'second request', () async {
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      await cancelWash(
        cubit,
        told: [2],
        outcome: CancelOutcome.waitingForConnection,
      );

      expect(
        states.last,
        MyBookingsLoaded([_valetRow], unsentCancellations: 2),
      );
      verifyNever(() => getUpcomingBookings());
    });

    test('when it is higher: it is from the moment the cancellation sat '
        'in the outbox, and the one after it is still on its way', () async {
      final cubit = build(MyBookingsLoaded(_shown));

      await cancelWash(cubit, told: [1], outcome: CancelOutcome.confirmed);

      expect(states, [
        MyBookingsLoaded(_shown, cancellingId: 'bkg-1'),
        MyBookingsLoaded([_valetRow]),
      ]);

      // The number that was on its way arrives and changes nothing.
      unsentChanges.add(0);
      await delivered();

      expect(states, hasLength(2));
      verifyNever(() => getUpcomingBookings());
    });

    test('when the outbox said nothing yet: the number from before plus '
        'this one, until it does', () async {
      backendLists([_valetRow, _polishRow]);
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      await cancelWash(
        cubit,
        told: [],
        outcome: CancelOutcome.waitingForConnection,
      );
      expect(
        states.last,
        MyBookingsLoaded([_valetRow], unsentCancellations: 2),
      );

      unsentChanges.add(1);
      await delivered();
      await delivered();

      expect(
        states.last,
        MyBookingsLoaded([_valetRow, _polishRow], unsentCancellations: 1),
      );
    });

    test('when it is from the cancellation before this one', () async {
      final cubit = build(
        MyBookingsLoaded([..._shown, _polishRow], unsentCancellations: 2),
      );
      await cancelWash(
        cubit,
        told: [3, 2, 1],
        outcome: CancelOutcome.waitingForConnection,
      );
      final afterFirst = states.last as MyBookingsLoaded;
      expect(afterFirst.unsentCancellations, 1);

      when(() => cancelBooking(any()))
          .thenAnswer((_) async => CancelOutcome.waitingForConnection);
      await cubit.cancel(afterFirst.bookings.first.booking);
      await delivered();

      expect((states.last as MyBookingsLoaded).unsentCancellations, 2);
    });

    test('when the cancellation fails: the list and the number stay', () async {
      when(() => cancelBooking(any()))
          .thenThrow(const CancellationTooLateException());
      final cubit = build(MyBookingsLoaded(_shown, unsentCancellations: 1));

      await cubit.cancel(_wash);
      await delivered();

      expect(
        states.last,
        MyBookingsLoaded(
          _shown,
          unsentCancellations: 1,
          cancelProblem: CancelProblem.tooLate,
        ),
      );
    });
  });
}
