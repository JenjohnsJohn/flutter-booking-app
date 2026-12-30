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
import 'package:booking_app/features/booking/presentation/pages/reschedule_booking_page.dart';
import 'package:booking_app/features/booking/presentation/widgets/slot_list.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockGetUpcomingBookings extends Mock implements GetUpcomingBookings {}

class _MockGetAvailableSlots extends Mock implements GetAvailableSlots {}

class _MockRescheduleBooking extends Mock implements RescheduleBooking {}

class _MockRescheduleBookingCubit extends MockCubit<RescheduleBookingState>
    implements RescheduleBookingCubit {}

// A Tuesday afternoon, and times on the Wednesday after.
final _wash = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 8, 14, 30),
);
final _upcoming = UpcomingBooking(booking: _wash, serviceName: 'Wash');
final _other = UpcomingBooking(
  booking: Booking(
    id: 'bkg-2',
    serviceId: 'svc-2',
    start: DateTime(2026, 12, 10, 14),
  ),
);
final _nine = TimeSlot(start: DateTime(2026, 12, 9, 9));
final _ten = TimeSlot(start: DateTime(2026, 12, 9, 10));
final _eleven = TimeSlot(start: DateTime(2026, 12, 9, 11));
final _moved = Booking(id: 'bkg-1', serviceId: 'svc-1', start: _nine.start);

// The Monday evening before.
final _savedAt = DateTime(2026, 12, 7, 18, 5);

RescheduleBookingReady _ready(
  List<TimeSlot> slots, {
  UpcomingBooking? upcoming,
  DateTime? slotsSavedAt,
  bool slotsBackendBusy = false,
  DateTime? movingTo,
  RescheduleProblem? problem,
}) => RescheduleBookingReady(
  upcoming: upcoming ?? _upcoming,
  slots: slots,
  slotsSavedAt: slotsSavedAt,
  slotsBackendBusy: slotsBackendBusy,
  movingTo: movingTo,
  problem: problem,
);

void main() {
  setUpAll(() {
    registerFallbackValue(_wash);
    registerFallbackValue(_nine.start);
    registerFallbackValue(_nine);
  });

  group('RescheduleBookingCubit.refresh', () {
    late _MockGetUpcomingBookings getUpcomingBookings;
    late _MockGetAvailableSlots getAvailableSlots;
    late _MockRescheduleBooking rescheduleBooking;
    // What the use cases answer, one after the other.
    late List<Future<UpcomingBookings> Function()> bookings;
    late List<Future<SlotsSnapshot> Function()> times;

    setUp(() {
      getUpcomingBookings = _MockGetUpcomingBookings();
      getAvailableSlots = _MockGetAvailableSlots();
      rescheduleBooking = _MockRescheduleBooking();
      bookings = [];
      times = [];
      when(() => getUpcomingBookings())
          .thenAnswer((_) => bookings.removeAt(0)());
      when(() => getAvailableSlots(any()))
          .thenAnswer((_) => times.removeAt(0)());
    });

    RescheduleBookingCubit build() => RescheduleBookingCubit(
      getUpcomingBookings,
      getAvailableSlots,
      rescheduleBooking,
    );

    void answerBookings([List<UpcomingBooking>? list]) =>
        bookings.add(() async => UpcomingBookings(list ?? [_other, _upcoming]));

    /// A cubit that shows [slots] for the wash.
    Future<RescheduleBookingCubit> loaded(
      List<TimeSlot> slots, {
      DateTime? savedAt,
      bool backendBusy = false,
    }) async {
      answerBookings();
      times.add(
        () async =>
            SlotsSnapshot(slots, savedAt: savedAt, backendBusy: backendBusy),
      );
      final cubit = build();
      await cubit.load('bkg-1');
      clearInteractions(getUpcomingBookings);
      clearInteractions(getAvailableSlots);
      return cubit;
    }

    /// What [cubit] emits from now on.
    List<RescheduleBookingState> record(RescheduleBookingCubit cubit) {
      final states = <RescheduleBookingState>[];
      final sub = cubit.stream.listen(states.add);
      addTearDown(sub.cancel);
      return states;
    }

    test('does nothing before the page is loaded', () async {
      final cubit = build();

      await cubit.refresh('bkg-1');

      expect(cubit.state, const RescheduleBookingLoading());
      verifyNever(() => getUpcomingBookings());
      verifyNever(() => getAvailableSlots(any()));
    });

    test('does nothing after a load that failed', () async {
      bookings.add(() async => throw const BookingException('boom'));
      final cubit = build();
      await cubit.load('bkg-1');
      clearInteractions(getUpcomingBookings);

      await cubit.refresh('bkg-1');

      expect(cubit.state, const RescheduleBookingLoadFailure());
      verifyNever(() => getUpcomingBookings());
    });

    test('does nothing when there was no such booking', () async {
      answerBookings([_other]);
      final cubit = build();
      await cubit.load('bkg-1');
      clearInteractions(getUpcomingBookings);

      await cubit.refresh('bkg-1');

      expect(cubit.state, const RescheduleBookingNotFound());
      verifyNever(() => getUpcomingBookings());
    });

    test('does nothing once the booking was moved', () async {
      final cubit = await loaded([_nine]);
      when(() => rescheduleBooking(any(), any()))
          .thenAnswer((_) async => _moved);
      await cubit.reschedule(_nine);

      await cubit.refresh('bkg-1');

      expect(cubit.state, RescheduleBookingDone(_moved));
      verifyNever(() => getUpcomingBookings());
    });

    test('does nothing while the booking is being moved', () async {
      final cubit = await loaded([_nine, _ten]);
      final move = Completer<Booking>();
      when(() => rescheduleBooking(any(), any()))
          .thenAnswer((_) => move.future);
      final moving = cubit.reschedule(_nine);
      final states = record(cubit);

      await cubit.refresh('bkg-1');
      await pumpEventQueue();

      expect(states, isEmpty);
      verifyNever(() => getUpcomingBookings());
      verifyNever(() => getAvailableSlots(any()));
      move.complete(_moved);
      await moving;
    });

    test('asks for the bookings once and for the times of the service '
        'the booking has now', () async {
      final cubit = await loaded([_nine]);
      // The booking is for another service now.
      final elsewhere = UpcomingBooking(
        booking: Booking(id: 'bkg-1', serviceId: 'svc-9', start: _wash.start),
        serviceName: 'Polish',
      );
      answerBookings([elsewhere]);
      times.add(() async => SlotsSnapshot([_ten]));

      await cubit.refresh('bkg-1');

      verify(() => getUpcomingBookings()).called(1);
      verify(() => getAvailableSlots('svc-9')).called(1);
      verifyNoMoreInteractions(getAvailableSlots);
      expect(cubit.state, _ready([_ten], upcoming: elsewhere));
    });

    test('looks for the booking with the id it is given', () async {
      final cubit = await loaded([_nine]);
      answerBookings();
      times.add(() async => SlotsSnapshot([_eleven]));

      await cubit.refresh('bkg-2');

      verify(() => getAvailableSlots('svc-2')).called(1);
      expect(cubit.state, _ready([_eleven], upcoming: _other));
    });

    test('replaces the times without a loading state between', () async {
      final cubit = await loaded([_nine, _ten]);
      final states = record(cubit);
      // 9:00 was taken meanwhile, 11:00 became free.
      answerBookings();
      times.add(() async => SlotsSnapshot([_ten, _eleven]));

      await cubit.refresh('bkg-1');
      await pumpEventQueue();

      expect(states, [
        _ready([_ten, _eleven]),
      ]);
    });

    test('emits nothing when nothing changed', () async {
      final cubit = await loaded([_nine]);
      final states = record(cubit);
      answerBookings();
      times.add(() async => SlotsSnapshot([_nine]));

      await cubit.refresh('bkg-1');
      await pumpEventQueue();

      expect(states, isEmpty);
    });

    test('shows the new time of a booking that was moved elsewhere', () async {
      final cubit = await loaded([_nine]);
      final later = UpcomingBooking(
        booking: Booking(id: 'bkg-1', serviceId: 'svc-1', start: _ten.start),
        serviceName: 'Wash',
      );
      answerBookings([later]);
      times.add(() async => SlotsSnapshot([_nine]));

      await cubit.refresh('bkg-1');

      expect(cubit.state, _ready([_nine], upcoming: later));
    });

    test('an empty list gets the time that became free', () async {
      final cubit = await loaded(const []);
      answerBookings();
      times.add(() async => SlotsSnapshot([_eleven]));

      await cubit.refresh('bkg-1');

      expect(cubit.state, _ready([_eleven]));
    });

    test('a saved copy is replaced by what the backend says now', () async {
      final cubit = await loaded([_nine, _ten], savedAt: _savedAt);
      answerBookings();
      times.add(() async => SlotsSnapshot([_ten]));

      await cubit.refresh('bkg-1');

      expect(cubit.state, _ready([_ten]));
    });

    test('times that were current become the saved copy when the '
        'connection has gone', () async {
      final cubit = await loaded([_nine]);
      answerBookings();
      times.add(() async => SlotsSnapshot([_nine], savedAt: _savedAt));

      await cubit.refresh('bkg-1');

      expect(cubit.state, _ready([_nine], slotsSavedAt: _savedAt));
    });

    test('passes on that the backend is busy', () async {
      final cubit = await loaded([_nine]);
      answerBookings();
      times.add(
        () async =>
            SlotsSnapshot([_nine], savedAt: _savedAt, backendBusy: true),
      );

      await cubit.refresh('bkg-1');

      expect(
        cubit.state,
        _ready([_nine], slotsSavedAt: _savedAt, slotsBackendBusy: true),
      );
    });

    test('the note about a move that did not go through leaves with the '
        'old list', () async {
      final cubit = await loaded([_nine, _ten]);
      when(() => rescheduleBooking(any(), any()))
          .thenThrow(const SlotUnavailableException());
      await cubit.reschedule(_nine);
      expect(cubit.state, _ready([_ten], problem: .slotUnavailable));
      answerBookings();
      times.add(() async => SlotsSnapshot([_ten, _eleven]));

      await cubit.refresh('bkg-1');

      expect(cubit.state, _ready([_ten, _eleven]));
    });

    test('says so when the booking is no longer upcoming, and does not ask '
        'for times', () async {
      final cubit = await loaded([_nine]);
      answerBookings([_other]);

      await cubit.refresh('bkg-1');

      expect(cubit.state, const RescheduleBookingNotFound());
      verifyNever(() => getAvailableSlots(any()));
    });

    test('keeps everything when the bookings cannot be loaded, and '
        'completes', () async {
      final cubit = await loaded([_nine], savedAt: _savedAt);
      final states = record(cubit);
      bookings.add(() async => throw const BookingException('boom'));

      await expectLater(cubit.refresh('bkg-1'), completes);
      await pumpEventQueue();

      expect(states, isEmpty);
      expect(cubit.state, _ready([_nine], slotsSavedAt: _savedAt));
      verifyNever(() => getAvailableSlots(any()));
    });

    test('keeps everything when the times cannot be loaded, and '
        'completes', () async {
      final cubit = await loaded([_nine]);
      final states = record(cubit);
      answerBookings();
      times.add(() async => throw const BookingException('boom'));

      await expectLater(cubit.refresh('bkg-1'), completes);
      await pumpEventQueue();

      expect(states, isEmpty);
      expect(cubit.state, _ready([_nine]));
    });

    test('keeps the note of a failed move when the pull fails', () async {
      final cubit = await loaded([_nine]);
      when(() => rescheduleBooking(any(), any()))
          .thenThrow(const BookingException('boom'));
      await cubit.reschedule(_nine);
      bookings.add(() async => throw const BookingException('boom'));

      await cubit.refresh('bkg-1');

      expect(cubit.state, _ready([_nine], problem: .failed));
    });

    test('an error that is not a BookingException is not swallowed', () async {
      final cubit = await loaded([_nine]);
      answerBookings();
      times.add(() async => throw StateError('a bug'));

      await expectLater(cubit.refresh('bkg-1'), throwsStateError);
    });

    test('drops its answer when a move began while the bookings were '
        'out, and does not ask for times', () async {
      final cubit = await loaded([_nine, _ten]);
      final pulled = Completer<UpcomingBookings>();
      bookings.add(() => pulled.future);
      final move = Completer<Booking>();
      when(() => rescheduleBooking(any(), any()))
          .thenAnswer((_) => move.future);

      final refreshed = cubit.refresh('bkg-1');
      final moving = cubit.reschedule(_nine);
      pulled.complete(UpcomingBookings([_other]));
      await refreshed;

      // Not "no such booking", and the list is still locked.
      expect(cubit.state, _ready([_nine, _ten], movingTo: _nine.start));
      verifyNever(() => getAvailableSlots(any()));
      move.complete(_moved);
      await moving;
      expect(cubit.state, RescheduleBookingDone(_moved));
    });

    test('drops its answer when a move began while the times were '
        'out', () async {
      final cubit = await loaded([_nine, _ten]);
      answerBookings();
      final pulled = Completer<SlotsSnapshot>();
      times.add(() => pulled.future);
      final move = Completer<Booking>();
      when(() => rescheduleBooking(any(), any()))
          .thenAnswer((_) => move.future);

      final refreshed = cubit.refresh('bkg-1');
      await pumpEventQueue();
      final moving = cubit.reschedule(_nine);
      pulled.complete(SlotsSnapshot([_eleven]));
      await refreshed;

      expect(cubit.state, _ready([_nine, _ten], movingTo: _nine.start));
      move.complete(_moved);
      await moving;
    });

    test('does not put the times back after the booking was moved', () async {
      final cubit = await loaded([_nine, _ten]);
      answerBookings();
      final pulled = Completer<SlotsSnapshot>();
      times.add(() => pulled.future);
      when(() => rescheduleBooking(any(), any()))
          .thenAnswer((_) async => _moved);

      final refreshed = cubit.refresh('bkg-1');
      await pumpEventQueue();
      await cubit.reschedule(_nine);
      pulled.complete(SlotsSnapshot([_eleven]));
      await refreshed;

      expect(cubit.state, RescheduleBookingDone(_moved));
    });

    test('drops its answer when a move failed meanwhile: its note '
        'stays', () async {
      final cubit = await loaded([_nine, _ten]);
      answerBookings();
      final pulled = Completer<SlotsSnapshot>();
      times.add(() => pulled.future);
      when(() => rescheduleBooking(any(), any()))
          .thenThrow(const RescheduleTooLateException());

      final refreshed = cubit.refresh('bkg-1');
      await pumpEventQueue();
      await cubit.reschedule(_nine);
      pulled.complete(SlotsSnapshot([_eleven]));
      await refreshed;

      expect(cubit.state, _ready([_nine, _ten], problem: .tooLate));
    });

    test('drops its answer when the page was loaded meanwhile', () async {
      final cubit = await loaded([_nine]);
      final pulled = Completer<UpcomingBookings>();
      bookings.add(() => pulled.future);
      answerBookings();
      times.add(() async => SlotsSnapshot([_ten]));

      final refreshed = cubit.refresh('bkg-1');
      await cubit.load('bkg-1');
      pulled.complete(UpcomingBookings([_other]));
      await refreshed;

      expect(cubit.state, _ready([_ten]));
    });

    test('drops its answer while a load is still out', () async {
      final cubit = await loaded([_nine]);
      answerBookings();
      final pulled = Completer<SlotsSnapshot>();
      times.add(() => pulled.future);
      final loading = Completer<UpcomingBookings>();
      bookings.add(() => loading.future);

      final refreshed = cubit.refresh('bkg-1');
      await pumpEventQueue();
      final load = cubit.load('bkg-1');
      pulled.complete(SlotsSnapshot([_eleven]));
      await refreshed;

      expect(cubit.state, const RescheduleBookingLoading());
      times.add(() async => SlotsSnapshot([_ten]));
      loading.complete(UpcomingBookings([_upcoming]));
      await load;
      expect(cubit.state, _ready([_ten]));
    });

    test('of two pulls the one that answers first wins', () async {
      final cubit = await loaded([_nine]);
      answerBookings();
      answerBookings();
      final first = Completer<SlotsSnapshot>();
      final second = Completer<SlotsSnapshot>();
      times
        ..add(() => first.future)
        ..add(() => second.future);

      final one = cubit.refresh('bkg-1');
      final two = cubit.refresh('bkg-1');
      await pumpEventQueue();
      second.complete(SlotsSnapshot([_ten]));
      await two;
      first.complete(SlotsSnapshot([_eleven]));
      await one;

      expect(cubit.state, _ready([_ten]));
    });

    test('does not emit after the cubit was closed', () async {
      final cubit = await loaded([_nine]);
      final pulled = Completer<UpcomingBookings>();
      bookings.add(() => pulled.future);

      final refreshed = cubit.refresh('bkg-1');
      await cubit.close();
      pulled.complete(UpcomingBookings([_upcoming]));

      await expectLater(refreshed, completes);
      verifyNever(() => getAvailableSlots(any()));
    });

    test('does not emit when the cubit was closed while the times were '
        'out', () async {
      final cubit = await loaded([_nine]);
      answerBookings();
      final pulled = Completer<SlotsSnapshot>();
      times.add(() => pulled.future);

      final refreshed = cubit.refresh('bkg-1');
      await pumpEventQueue();
      await cubit.close();
      pulled.complete(SlotsSnapshot([_eleven]));

      await expectLater(refreshed, completes);
    });
  });

  group('RescheduleBookingPage', () {
    late _MockRescheduleBookingCubit cubit;
    late Completer<void> refreshed;

    setUp(() {
      cubit = _MockRescheduleBookingCubit();
      when(() => cubit.load(any())).thenAnswer((_) async {});
      when(() => cubit.reschedule(any())).thenAnswer((_) async {});
    });

    Future<void> pumpPage(WidgetTester tester, RescheduleBookingState state) {
      // Made here and not in setUp: a future completes in the zone it was
      // made in, and only the test body runs in the zone the tester pumps.
      refreshed = Completer<void>();
      when(() => cubit.refresh(any())).thenAnswer((_) => refreshed.future);
      when(() => cubit.state).thenReturn(state);
      return tester.pumpWidget(
        localizedApp(
          home: BlocProvider<RescheduleBookingCubit>.value(
            value: cubit,
            child: RescheduleBookingPage(
              bookingId: 'bkg-1',
              onDone: () {},
              onBackToBookings: () {},
            ),
          ),
        ),
      );
    }

    /// Pulls down and lets the indicator arrive; it turns until
    /// [refreshed] completes, so no pumpAndSettle here.
    Future<void> pull(WidgetTester tester, Finder what) async {
      await tester.drag(what, const Offset(0, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('a pull on the times asks the cubit for this booking and '
        'shows the indicator until it is done', (tester) async {
      await pumpPage(tester, _ready([_nine, _ten]));

      await pull(tester, find.text('Wednesday, December 9, 2026'));

      verify(() => cubit.refresh('bkg-1')).called(1);
      verifyNever(() => cubit.load(any()));
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      // The booking and the times stay.
      expect(find.text('Wash'), findsOneWidget);
      expect(find.text('9:00\u202fAM'), findsOneWidget);
      expect(find.text('10:00\u202fAM'), findsOneWidget);

      refreshed.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('a pull that begins on the booking counts', (tester) async {
      await pumpPage(tester, _ready([_nine]));

      // The booking is the head of the list.
      await pull(tester, find.text('Wash'));

      verify(() => cubit.refresh('bkg-1')).called(1);
    });

    testWidgets('a short pull does nothing', (tester) async {
      await pumpPage(tester, _ready([_nine]));

      await tester.drag(find.text('Wash'), const Offset(0, 20));
      await tester.pumpAndSettle();

      verifyNever(() => cubit.refresh(any()));
    });

    testWidgets('one time that does not fill the screen can be pulled, '
        'below it too', (tester) async {
      await pumpPage(tester, _ready([_nine]));

      final list = tester.getRect(find.byType(CustomScrollView));
      await tester.dragFrom(
        Offset(list.center.dx, list.bottom - 40),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh('bkg-1')).called(1);
    });

    testWidgets('"No free times" can be pulled', (tester) async {
      await pumpPage(tester, _ready(const []));

      await pull(tester, find.textContaining('No free times'));

      verify(() => cubit.refresh('bkg-1')).called(1);
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    });

    testWidgets('a saved copy can be pulled, and "Try again" still loads', (
      tester,
    ) async {
      await pumpPage(tester, _ready([_nine, _ten], slotsSavedAt: _savedAt));

      await pull(tester, find.text('Wednesday, December 9, 2026'));
      verify(() => cubit.refresh('bkg-1')).called(1);
      verifyNever(() => cubit.load(any()));
      refreshed.complete();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Try again'));
      await tester.pump();
      verify(() => cubit.load('bkg-1')).called(1);
      verifyNever(() => cubit.refresh(any()));
    });

    testWidgets('a pull with a note about a failed move on screen '
        'counts', (tester) async {
      await pumpPage(tester, _ready([_nine], problem: .failed));

      await pull(tester, find.text('Wash'));

      verify(() => cubit.refresh('bkg-1')).called(1);
    });

    testWidgets('while the booking is being moved a pull shows no '
        'indicator and asks for nothing', (tester) async {
      await pumpPage(tester, _ready([_nine, _ten], movingTo: _nine.start));

      await tester.drag(
        find.text('Wednesday, December 9, 2026'),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verifyNever(() => cubit.refresh(any()));
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      // The bar of the move is the only thing that turns.
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('the list keeps its place when a move starts', (tester) async {
      final slots = [
        for (var day = 9; day < 20; day++)
          for (var hour = 9; hour < 17; hour++)
            TimeSlot(start: DateTime(2026, 12, day, hour)),
      ];
      final states = StreamController<RescheduleBookingState>();
      addTearDown(states.close);
      whenListen(cubit, states.stream, initialState: _ready(slots));
      refreshed = Completer<void>();
      when(() => cubit.refresh(any())).thenAnswer((_) => refreshed.future);
      await tester.pumpWidget(
        localizedApp(
          home: BlocProvider<RescheduleBookingCubit>.value(
            value: cubit,
            child: RescheduleBookingPage(
              bookingId: 'bkg-1',
              onDone: () {},
              onBackToBookings: () {},
            ),
          ),
        ),
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      final position = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!
          .position;
      final before = position.pixels;
      expect(before, greaterThan(0));

      states.add(_ready(slots, movingTo: slots.last.start));
      await tester.pump();
      await tester.pump();

      final after = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!
          .position;
      expect(after.pixels, before);
      // The same list, not a new one in its place.
      expect(after, same(position));
    });

    testWidgets('a time can still be tapped during a pull', (tester) async {
      await pumpPage(tester, _ready([_nine, _ten]));

      await pull(tester, find.text('Wednesday, December 9, 2026'));
      await tester.tap(find.text('10:00\u202fAM'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The question whether to move the booking.
      expect(find.text('Move the booking to this time?'), findsOneWidget);
      expect(find.text('Keep current time'), findsOneWidget);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('many times still scroll', (tester) async {
      final slots = [
        for (var day = 9; day < 20; day++)
          for (var hour = 9; hour < 17; hour++)
            TimeSlot(start: DateTime(2026, 12, day, hour)),
      ];
      await pumpPage(tester, _ready(slots));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(find.text('Wash'), findsNothing);
      verifyNever(() => cubit.refresh(any()));
    });

    testWidgets('the pages without times are not pulled', (tester) async {
      for (final state in const <RescheduleBookingState>[
        RescheduleBookingLoading(),
        RescheduleBookingLoadFailure(),
        RescheduleBookingNotFound(),
      ]) {
        await pumpPage(tester, state);
        expect(find.byType(RefreshIndicator), findsNothing, reason: '$state');
      }
      await pumpPage(tester, RescheduleBookingDone(_moved));
      expect(find.byType(RefreshIndicator), findsNothing);
    });
  });

  group('SlotList.canRefresh', () {
    Future<void> pumpList(
      WidgetTester tester, {
      required RefreshCallback onRefresh,
      required bool canRefresh,
    }) {
      return tester.pumpWidget(
        localizedApp(
          home: Scaffold(
            body: SlotList(
              slots: [_nine],
              onSlotSelected: (_) {},
              onRefresh: onRefresh,
              canRefresh: canRefresh,
            ),
          ),
        ),
      );
    }

    testWidgets('false: a pull calls nothing and shows no indicator', (
      tester,
    ) async {
      var calls = 0;
      await pumpList(tester, onRefresh: () async => calls++, canRefresh: false);

      await tester.drag(find.text('9:00\u202fAM'), const Offset(0, 300));
      await tester.pump();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      await tester.pumpAndSettle();

      expect(calls, 0);
    });

    testWidgets('false: the list still moves under a finger', (tester) async {
      await pumpList(tester, onRefresh: () async {}, canRefresh: false);

      expect(
        tester.widget<CustomScrollView>(find.byType(CustomScrollView)).physics,
        isA<AlwaysScrollableScrollPhysics>(),
      );
      expect(find.byType(RefreshIndicator), findsOneWidget);
    });

    testWidgets('back to true: the next pull calls onRefresh', (tester) async {
      var calls = 0;
      await pumpList(tester, onRefresh: () async => calls++, canRefresh: false);
      await pumpList(tester, onRefresh: () async => calls++, canRefresh: true);

      await tester.drag(find.text('9:00\u202fAM'), const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(calls, 1);
    });

    testWidgets('true by default', (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        localizedApp(
          home: Scaffold(
            body: SlotList(
              slots: [_nine],
              onSlotSelected: (_) {},
              onRefresh: () async => calls++,
            ),
          ),
        ),
      );

      await tester.drag(find.text('9:00\u202fAM'), const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(calls, 1);
    });
  });
}
