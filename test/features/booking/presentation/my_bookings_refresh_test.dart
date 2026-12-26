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
import 'package:booking_app/features/booking/presentation/pages/my_bookings_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockGetUpcomingBookings extends Mock implements GetUpcomingBookings {}

class _MockCancelBooking extends Mock implements CancelBooking {}

class _MockSendUnsentCancellations extends Mock
    implements SendUnsentCancellations {}

class _MockWatchUnsentCancellations extends Mock
    implements WatchUnsentCancellations {}

class _MockMyBookingsCubit extends MockCubit<MyBookingsState>
    implements MyBookingsCubit {}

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
final _savedAt = DateTime(2026, 12, 7, 18, 5);

void main() {
  setUpAll(() => registerFallbackValue(_wash));

  group('MyBookingsCubit.refresh', () {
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

    void stillWaiting(int count) =>
        when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
            .thenAnswer((_) async => UnsentCancellations(count));

    setUp(() {
      getUpcomingBookings = _MockGetUpcomingBookings();
      cancelBooking = _MockCancelBooking();
      sendUnsentCancellations = _MockSendUnsentCancellations();
      when(() => getUpcomingBookings())
          .thenAnswer((_) async => UpcomingBookings(_bookings));
      when(() => cancelBooking(any()))
          .thenAnswer((_) async => CancelOutcome.confirmed);
      stillWaiting(0);
      watchUnsentCancellations = _MockWatchUnsentCancellations();
      unsentChanges = StreamController<int>.broadcast();
      addTearDown(unsentChanges.close);
      when(() => watchUnsentCancellations())
          .thenAnswer((_) => unsentChanges.stream);
    });

    blocTest<MyBookingsCubit, MyBookingsState>(
      'puts the bookings as they are now in place of the list, with no '
      'progress indicator in between',
      build: build,
      seed: () => MyBookingsLoaded([_bookings[1]]),
      act: (cubit) => cubit.refresh(),
      expect: () => [MyBookingsLoaded(_bookings)],
      verify: (_) {
        // Pulling is asking, like a tap on "Try again".
        verify(() => sendUnsentCancellations(retryNow: true)).called(1);
        verify(() => getUpcomingBookings()).called(1);
      },
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'puts a booking made elsewhere in place of "no bookings"',
      build: build,
      seed: () => const MyBookingsLoaded([]),
      act: (cubit) => cubit.refresh(),
      expect: () => [MyBookingsLoaded(_bookings)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'emits nothing when there is still no booking',
      build: build,
      setUp: () =>
          when(() => getUpcomingBookings())
              .thenAnswer((_) async => const UpcomingBookings([])),
      seed: () => const MyBookingsLoaded([]),
      act: (cubit) => cubit.refresh(),
      expect: () => const <MyBookingsState>[],
      verify: (_) => verify(() => getUpcomingBookings()).called(1),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'sends the waiting cancellations before it asks for the bookings',
      build: build,
      seed: () => MyBookingsLoaded([_bookings[1]], unsentCancellations: 2),
      act: (cubit) => cubit.refresh(),
      verify: (_) => verifyInOrder([
        () => sendUnsentCancellations(retryNow: true),
        () => getUpcomingBookings(),
      ]),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'takes the note about the saved copy away when the backend answers',
      build: build,
      seed: () => MyBookingsLoaded(_bookings, savedAt: _savedAt),
      act: (cubit) => cubit.refresh(),
      expect: () => [MyBookingsLoaded(_bookings)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'shows a newer saved copy and why it is one',
      setUp: () => when(() => getUpcomingBookings()).thenAnswer(
        (_) async => UpcomingBookings(
          [_bookings[0]],
          savedAt: _savedAt,
          backendBusy: true,
        ),
      ),
      build: build,
      seed: () => MyBookingsLoaded(_bookings),
      act: (cubit) => cubit.refresh(),
      expect: () => [
        MyBookingsLoaded([_bookings[0]], savedAt: _savedAt, backendBusy: true),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'counts the cancellations that still wait, and says when they wait '
      'for a busy backend',
      setUp: () {
        stillWaiting(1);
        when(() => getUpcomingBookings()).thenAnswer(
          (_) async => UpcomingBookings(
            [_bookings[1]],
            savedAt: _savedAt,
            backendBusy: true,
          ),
        );
      },
      build: build,
      seed: () => MyBookingsLoaded([_bookings[1]], unsentCancellations: 1),
      act: (cubit) => cubit.refresh(),
      expect: () => [
        MyBookingsLoaded(
          [_bookings[1]],
          unsentCancellations: 1,
          unsentBackendBusy: true,
          savedAt: _savedAt,
          backendBusy: true,
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'does not call cancellations "waiting for a busy backend" when none '
      'waits',
      setUp: () => when(() => getUpcomingBookings()).thenAnswer(
        (_) async =>
            UpcomingBookings(_bookings, savedAt: _savedAt, backendBusy: true),
      ),
      build: build,
      seed: () => MyBookingsLoaded(
        _bookings,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
      act: (cubit) => cubit.refresh(),
      expect: () => [
        MyBookingsLoaded(_bookings, savedAt: _savedAt, backendBusy: true),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'takes the note about a cancellation that failed away with the old '
      'list',
      build: build,
      seed: () =>
          MyBookingsLoaded(_bookings, cancelProblem: CancelProblem.tooLate),
      act: (cubit) => cubit.refresh(),
      expect: () => [MyBookingsLoaded(_bookings)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'leaves the list alone when the bookings cannot be loaded',
      setUp: () =>
          when(() => getUpcomingBookings())
              .thenThrow(const BookingException('no')),
      build: build,
      seed: () =>
          MyBookingsLoaded([_bookings[1]], cancelProblem: CancelProblem.failed),
      act: (cubit) => cubit.refresh(),
      expect: () => <MyBookingsState>[],
      verify: (cubit) => expect(
        cubit.state,
        MyBookingsLoaded([_bookings[1]], cancelProblem: CancelProblem.failed),
      ),
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'leaves the list alone when sending the cancellations fails',
      setUp: () =>
          when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
              .thenThrow(const BookingException('no')),
      build: build,
      seed: () => MyBookingsLoaded(_bookings, unsentCancellations: 1),
      act: (cubit) => cubit.refresh(),
      expect: () => <MyBookingsState>[],
      verify: (_) => verifyNever(() => getUpcomingBookings()),
    );

    for (final (name, state) in <(String, MyBookingsState)>[
      ('while the list loads', const MyBookingsLoading()),
      ('on the page that says it could not load', const MyBookingsFailure()),
      (
        'while a booking is being cancelled',
        MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'),
      ),
      (
        'while the waiting cancellations are being sent',
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          isSendingUnsent: true,
        ),
      ),
    ]) {
      blocTest<MyBookingsCubit, MyBookingsState>(
        'does nothing $name',
        build: build,
        seed: () => state,
        act: (cubit) => cubit.refresh(),
        expect: () => <MyBookingsState>[],
        verify: (_) {
          verifyNever(
            () => sendUnsentCancellations(retryNow: any(named: 'retryNow')),
          );
          verifyNever(() => getUpcomingBookings());
        },
      );
    }

    test('completes only when the bookings are there', () async {
      final loaded = Completer<UpcomingBookings>();
      when(() => getUpcomingBookings()).thenAnswer((_) => loaded.future);
      final cubit = build()..emit(MyBookingsLoaded([_bookings[1]]));
      var done = false;

      final refreshing = cubit.refresh().then((_) => done = true);
      await Future<void>.delayed(Duration.zero);
      // The page keeps its indicator for as long as this is false.
      expect(done, isFalse);
      expect(cubit.state, MyBookingsLoaded([_bookings[1]]));

      loaded.complete(UpcomingBookings(_bookings));
      await refreshing;
      expect(done, isTrue);
      expect(cubit.state, MyBookingsLoaded(_bookings));
      await cubit.close();
    });

    test('drops a list from before a cancellation that started '
        'meanwhile', () async {
      final loaded = Completer<UpcomingBookings>();
      when(() => getUpcomingBookings()).thenAnswer((_) => loaded.future);
      final cubit = build()..emit(MyBookingsLoaded(_bookings));

      final refreshing = cubit.refresh();
      await Future<void>.delayed(Duration.zero);
      await cubit.cancel(_wash);
      // Asked before the cancellation: the cancelled booking is in it.
      loaded.complete(UpcomingBookings(_bookings));
      await refreshing;

      expect(cubit.state, MyBookingsLoaded([_bookings[1]]));
      await cubit.close();
    });

    test('leaves the bookings to the quiet reload when the number of '
        'waiting cancellations changes while they are sent', () async {
      final sent = Completer<UnsentCancellations>();
      when(() => sendUnsentCancellations(retryNow: true))
          .thenAnswer((_) => sent.future);
      final cubit = build()
        ..emit(MyBookingsLoaded([_bookings[1]], unsentCancellations: 1));

      final refreshing = cubit.refresh();
      unsentChanges.add(0);
      await Future<void>.delayed(Duration.zero);
      sent.complete(UnsentCancellations.none);
      await refreshing;
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state, MyBookingsLoaded(_bookings));
      // One request for the bookings, not one from each of the two.
      verify(() => getUpcomingBookings()).called(1);
      await cubit.close();
    });

    test('does not touch a cubit that was closed meanwhile', () async {
      final loaded = Completer<UpcomingBookings>();
      when(() => getUpcomingBookings()).thenAnswer((_) => loaded.future);
      final cubit = build()..emit(MyBookingsLoaded(_bookings));

      final refreshing = cubit.refresh();
      await Future<void>.delayed(Duration.zero);
      await cubit.close();
      loaded.complete(UpcomingBookings([_bookings[0]]));

      // Emitting after close would throw.
      await expectLater(refreshing, completes);
    });
  });

  group('pulling the list of "My bookings" down', () {
    late _MockMyBookingsCubit cubit;
    late Completer<void> refreshed;

    setUp(() => cubit = _MockMyBookingsCubit());

    Future<void> pumpPage(WidgetTester tester, MyBookingsState state) {
      // Made here and not in setUp: a future completes in the zone it was
      // made in, and only the test body runs in the zone the tester pumps.
      refreshed = Completer<void>();
      when(() => cubit.refresh()).thenAnswer((_) => refreshed.future);
      when(() => cubit.state).thenReturn(state);
      return tester.pumpWidget(
        localizedApp(
          home: BlocProvider<MyBookingsCubit>.value(
            value: cubit,
            child: MyBookingsPage(
              onBrowseServices: () {},
              onReschedule: (_) {},
            ),
          ),
        ),
      );
    }

    Future<void> pull(WidgetTester tester) async {
      await tester.drag(find.text('Wash'), const Offset(0, 300));
      // Not pumpAndSettle: the indicator turns until the cubit is done.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('asks the cubit once, and keeps the list and the indicator '
        'until the cubit is done', (tester) async {
      await pumpPage(tester, MyBookingsLoaded(_bookings));

      await pull(tester);

      verify(() => cubit.refresh()).called(1);
      verifyNever(() => cubit.load(retryNow: any(named: 'retryNow')));
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      expect(find.text('Wash'), findsOneWidget);
      expect(find.text('Full valet'), findsOneWidget);

      refreshed.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('works when a single booking leaves most of the screen '
        'empty', (tester) async {
      await pumpPage(tester, MyBookingsLoaded([_bookings[0]]));

      await pull(tester);

      verify(() => cubit.refresh()).called(1);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('works on a saved copy, beside "Try again"', (tester) async {
      await pumpPage(tester, MyBookingsLoaded(_bookings, savedAt: _savedAt));

      await pull(tester);

      verify(() => cubit.refresh()).called(1);
      expect(find.text('Try again'), findsOneWidget);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    for (final (name, state) in [
      (
        'while a booking is being cancelled',
        MyBookingsLoaded(_bookings, cancellingId: 'bkg-2'),
      ),
      (
        'while the waiting cancellations are being sent',
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          isSendingUnsent: true,
        ),
      ),
    ]) {
      testWidgets('shows no indicator $name', (tester) async {
        await pumpPage(tester, state);

        await tester.drag(find.text('Wash'), const Offset(0, 300));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        verifyNever(() => cubit.refresh());
        expect(find.byType(RefreshProgressIndicator), findsNothing);
      });
    }

    testWidgets('a short pull does not ask', (tester) async {
      await pumpPage(tester, MyBookingsLoaded(_bookings));

      await tester.drag(find.text('Wash'), const Offset(0, 20));
      await tester.pumpAndSettle();

      verifyNever(() => cubit.refresh());
    });
  });

  group('pulling "You have no upcoming bookings" down', () {
    late _MockMyBookingsCubit cubit;
    late Completer<void> refreshed;
    late int browseCalls;

    setUp(() => cubit = _MockMyBookingsCubit());

    Future<void> pumpPage(
      WidgetTester tester, {
      Locale locale = const Locale('en'),
    }) {
      // Made here, not in setUp: see the group above.
      refreshed = Completer<void>();
      browseCalls = 0;
      when(() => cubit.refresh()).thenAnswer((_) => refreshed.future);
      when(() => cubit.state).thenReturn(const MyBookingsLoaded([]));
      return tester.pumpWidget(
        localizedApp(
          locale: locale,
          home: BlocProvider<MyBookingsCubit>.value(
            value: cubit,
            child: MyBookingsPage(
              onBrowseServices: () => browseCalls++,
              onReschedule: (_) {},
            ),
          ),
        ),
      );
    }

    testWidgets('asks the cubit once, and keeps the sentence and the '
        'indicator until the cubit is done', (tester) async {
      await pumpPage(tester);

      await tester.drag(
        find.text('You have no upcoming bookings.'),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh()).called(1);
      verifyNever(() => cubit.load(retryNow: any(named: 'retryNow')));
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      expect(find.text('You have no upcoming bookings.'), findsOneWidget);

      refreshed.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('works from the empty part of the page, below the app bar', (
      tester,
    ) async {
      await pumpPage(tester);
      final bar = tester.getRect(find.byType(AppBar));
      final sentence = tester.getRect(
        find.text('You have no upcoming bookings.'),
      );
      final start = Offset(sentence.center.dx, bar.bottom + 40);
      expect(start.dy, lessThan(sentence.top - 40));

      await tester.dragFrom(start, const Offset(0, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh()).called(1);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('works in German', (tester) async {
      await pumpPage(tester, locale: const Locale('de'));

      await tester.drag(
        find.text('Es stehen keine Buchungen an.'),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh()).called(1);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('the button to the catalogue works as before', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text('Browse services'));
      await tester.pumpAndSettle();

      expect(browseCalls, 1);
      verifyNever(() => cubit.refresh());
    });

    testWidgets('the bookings that arrive take the place of the sentence', (
      tester,
    ) async {
      final states = StreamController<MyBookingsState>();
      addTearDown(states.close);
      whenListen(
        cubit,
        states.stream,
        initialState: const MyBookingsLoaded([]),
      );
      refreshed = Completer<void>();
      when(() => cubit.refresh()).thenAnswer((_) => refreshed.future);
      await tester.pumpWidget(
        localizedApp(
          home: BlocProvider<MyBookingsCubit>.value(
            value: cubit,
            child: MyBookingsPage(
              onBrowseServices: () {},
              onReschedule: (_) {},
            ),
          ),
        ),
      );
      await tester.drag(
        find.text('You have no upcoming bookings.'),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      states.add(MyBookingsLoaded(_bookings));
      refreshed.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('You have no upcoming bookings.'), findsNothing);
      expect(find.text('Wash'), findsOneWidget);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('the page with a failed load cannot be pulled', (tester) async {
      when(() => cubit.state).thenReturn(const MyBookingsFailure());
      await tester.pumpWidget(
        localizedApp(
          home: BlocProvider<MyBookingsCubit>.value(
            value: cubit,
            child: MyBookingsPage(
              onBrowseServices: () {},
              onReschedule: (_) {},
            ),
          ),
        ),
      );

      await tester.drag(find.byType(FilledButton), const Offset(0, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // It has "Try again", and `refresh` does nothing without a list.
      verifyNever(() => cubit.refresh());
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });
  });
}
