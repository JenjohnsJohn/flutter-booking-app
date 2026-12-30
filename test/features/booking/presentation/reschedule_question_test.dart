import 'dart:async';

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
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

// The question "Move the booking to this time?" and a pull on the list
// under it. A finger cannot pull while the question is open, but a pull
// can still be out when a time is tapped: its answer then arrives under
// the question. The page runs with its real cubit here, because what
// matters is what the two do together.

class _MockGetUpcomingBookings extends Mock implements GetUpcomingBookings {}

class _MockGetAvailableSlots extends Mock implements GetAvailableSlots {}

class _MockRescheduleBooking extends Mock implements RescheduleBooking {}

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

// The same booking after someone moved it to the Tuesday morning.
final _washEarlier = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 8, 9, 30),
);

const _nineText = '9:00\u202fAM';
const _tenText = '10:00\u202fAM';
const _elevenText = '11:00\u202fAM';
const _question = 'Move the booking to this time?';
const _notPossible = 'This booking can no longer be changed.';

void main() {
  late _MockGetUpcomingBookings getUpcomingBookings;
  late _MockGetAvailableSlots getAvailableSlots;
  late _MockRescheduleBooking rescheduleBooking;
  late RescheduleBookingCubit cubit;
  // What the pull is still waiting for. Made in the test body: a future
  // completes in the zone it was made in, and only the body runs in the
  // zone the tester pumps.
  late Completer<UpcomingBookings> bookings;
  late Completer<SlotsSnapshot> times;

  setUpAll(() {
    registerFallbackValue(_wash);
    registerFallbackValue(_nine.start);
  });

  setUp(() {
    getUpcomingBookings = _MockGetUpcomingBookings();
    getAvailableSlots = _MockGetAvailableSlots();
    rescheduleBooking = _MockRescheduleBooking();
    cubit = RescheduleBookingCubit(
      getUpcomingBookings,
      getAvailableSlots,
      rescheduleBooking,
    );
  });

  tearDown(() => cubit.close());

  /// The page with nine and ten o'clock on it, a pull that is still out
  /// and the question for ten o'clock open above it.
  Future<void> pumpQuestionDuringPull(WidgetTester tester) async {
    when(() => getUpcomingBookings())
        .thenAnswer((_) async => UpcomingBookings([_other, _upcoming]));
    when(() => getAvailableSlots(any()))
        .thenAnswer((_) async => SlotsSnapshot([_nine, _ten]));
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
    unawaited(cubit.load('bkg-1'));
    await tester.pump();
    await tester.pump();
    expect(find.text(_tenText), findsOneWidget);

    // From here on the backend takes its time.
    bookings = Completer<UpcomingBookings>();
    times = Completer<SlotsSnapshot>();
    when(() => getUpcomingBookings()).thenAnswer((_) => bookings.future);
    when(() => getAvailableSlots(any())).thenAnswer((_) => times.future);
    clearInteractions(getUpcomingBookings);
    clearInteractions(getAvailableSlots);

    await tester.drag(
      find.text('Wednesday, December 9, 2026'),
      const Offset(0, 300),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    verify(() => getUpcomingBookings()).called(1);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);

    await tester.tap(find.text(_tenText));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(_question), findsOneWidget);
  }

  /// The pull gets its answer: the booking is still upcoming and [slots]
  /// are free now.
  Future<void> answerPull(
    WidgetTester tester,
    List<TimeSlot> slots, {
    UpcomingBooking? upcoming,
    DateTime? savedAt,
  }) async {
    bookings.complete(UpcomingBookings([_other, upcoming ?? _upcoming]));
    await tester.pump();
    times.complete(SlotsSnapshot(slots, savedAt: savedAt));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Finder inQuestion(Finder what) =>
      find.descendant(of: find.byType(AlertDialog), matching: what);

  testWidgets('the question stays when the pull answers under it, and it '
      'still names the time that was tapped', (tester) async {
    await pumpQuestionDuringPull(tester);

    await answerPull(tester, [_ten, _eleven]);

    expect(find.text(_question), findsOneWidget);
    expect(
      inQuestion(find.text('Wednesday, December 9, 2026, $_tenText')),
      findsOneWidget,
    );
    // The list under it is the new one, and its indicator is gone.
    expect(find.text(_nineText), findsNothing);
    expect(find.text(_elevenText), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    verifyNever(() => rescheduleBooking(any(), any()));
  });

  testWidgets('"Move booking" after the pull answered sends the time that '
      'was tapped, once', (tester) async {
    when(() => rescheduleBooking(any(), any())).thenAnswer(
      (_) async => Booking(id: 'bkg-1', serviceId: 'svc-1', start: _ten.start),
    );
    await pumpQuestionDuringPull(tester);
    await answerPull(tester, [_ten, _eleven]);

    await tester.tap(inQuestion(find.text('Move booking')));
    await tester.pumpAndSettle();

    verify(() => rescheduleBooking(_wash, _ten.start)).called(1);
    expect(find.text(_question), findsNothing);
    expect(find.text('Your booking was moved.'), findsOneWidget);
    expect(find.text('Wednesday, December 9, 2026, $_tenText'), findsOneWidget);
  });

  testWidgets('a time that left the list under the question is still '
      'sent, and the page shows what the backend says to it', (tester) async {
    when(() => rescheduleBooking(any(), any()))
        .thenThrow(const SlotUnavailableException());
    await pumpQuestionDuringPull(tester);
    // Someone else took ten o'clock.
    await answerPull(tester, [_nine, _eleven]);
    expect(inQuestion(find.textContaining(_tenText)), findsOneWidget);

    await tester.tap(inQuestion(find.text('Move booking')));
    await tester.pumpAndSettle();

    // The backend decides, not a list that may be a copy.
    verify(() => rescheduleBooking(_wash, _ten.start)).called(1);
    expect(
      find.text('That time is no longer available. Please choose another one.'),
      findsOneWidget,
    );
    // The times of the pull, not the ones the question was opened on.
    expect(find.text(_nineText), findsOneWidget);
    expect(find.text(_elevenText), findsOneWidget);
    expect(find.text(_tenText), findsNothing);
  });

  testWidgets('the move is sent for the booking as the pull found it', (
    tester,
  ) async {
    when(() => rescheduleBooking(any(), any())).thenAnswer(
      (_) async => Booking(id: 'bkg-1', serviceId: 'svc-1', start: _ten.start),
    );
    await pumpQuestionDuringPull(tester);
    // Moved on another device while the question was open.
    await answerPull(tester, [
      _nine,
      _ten,
    ], upcoming: UpcomingBooking(booking: _washEarlier, serviceName: 'Wash'));
    expect(find.textContaining('9:30\u202fAM'), findsOneWidget);

    await tester.tap(inQuestion(find.text('Move booking')));
    await tester.pumpAndSettle();

    verify(() => rescheduleBooking(_washEarlier, _ten.start)).called(1);
    verifyNever(() => rescheduleBooking(_wash, any()));
  });

  testWidgets('"Keep current time" after the pull answered sends nothing '
      'and leaves the new times', (tester) async {
    await pumpQuestionDuringPull(tester);
    await answerPull(tester, [_ten, _eleven]);

    await tester.tap(find.text('Keep current time'));
    await tester.pumpAndSettle();

    verifyNever(() => rescheduleBooking(any(), any()));
    expect(find.text(_question), findsNothing);
    expect(find.text(_nineText), findsNothing);
    expect(find.text(_tenText), findsOneWidget);
    expect(find.text(_elevenText), findsOneWidget);
    expect(cubit.state, isA<RescheduleBookingReady>());
  });

  testWidgets('a saved copy that arrives under the question is said on the '
      'page once the question is answered', (tester) async {
    await pumpQuestionDuringPull(tester);
    // The connection went after the bookings were read.
    await answerPull(tester, [
      _nine,
      _ten,
    ], savedAt: DateTime(2026, 12, 7, 18, 5));

    await tester.tap(find.text('Keep current time'));
    await tester.pumpAndSettle();

    final state = cubit.state as RescheduleBookingReady;
    expect(state.slotsSavedAt, DateTime(2026, 12, 7, 18, 5));
    expect(find.text('Try again'), findsOneWidget);
    verifyNever(() => rescheduleBooking(any(), any()));
  });

  testWidgets('the booking is no longer upcoming when the pull answers: '
      'the page says so, and "Move booking" sends nothing', (tester) async {
    await pumpQuestionDuringPull(tester);

    // Cancelled on another device.
    bookings.complete(UpcomingBookings([_other]));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(cubit.state, const RescheduleBookingNotFound());
    expect(find.text(_notPossible), findsOneWidget);
    verifyNever(() => getAvailableSlots(any()));
    // The question is not taken away from under the finger.
    expect(find.text(_question), findsOneWidget);

    await tester.tap(inQuestion(find.text('Move booking')));
    await tester.pumpAndSettle();

    verifyNever(() => rescheduleBooking(any(), any()));
    expect(find.text(_question), findsNothing);
    expect(find.text(_notPossible), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Move booking" while the pull is still out: the booking is '
      'moved, and the late answer of the pull changes nothing', (tester) async {
    final moved = Completer<Booking>();
    when(() => rescheduleBooking(any(), any())).thenAnswer((_) => moved.future);
    await pumpQuestionDuringPull(tester);

    await tester.tap(inQuestion(find.text('Move booking')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    verify(() => rescheduleBooking(_wash, _ten.start)).called(1);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // The pull answers while the move is on its way.
    bookings.complete(UpcomingBookings([_other, _upcoming]));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    verifyNever(() => getAvailableSlots(any()));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text(_nineText), findsOneWidget);

    moved.complete(Booking(id: 'bkg-1', serviceId: 'svc-1', start: _ten.start));
    await tester.pumpAndSettle();

    expect(find.text('Your booking was moved.'), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    verifyNever(() => getAvailableSlots(any()));
  });

  testWidgets('the pull fails under the question: the question and the '
      'times stay, and the move is still sent', (tester) async {
    when(() => rescheduleBooking(any(), any())).thenAnswer(
      (_) async => Booking(id: 'bkg-1', serviceId: 'svc-1', start: _ten.start),
    );
    await pumpQuestionDuringPull(tester);

    bookings.completeError(const BookingException('no connection'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(_question), findsOneWidget);
    expect(find.text(_nineText), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);

    await tester.tap(inQuestion(find.text('Move booking')));
    await tester.pumpAndSettle();

    verify(() => rescheduleBooking(_wash, _ten.start)).called(1);
    expect(find.text('Your booking was moved.'), findsOneWidget);
  });

  testWidgets('a finger drawn down beside the question pulls nothing and '
      'leaves the question open', (tester) async {
    await pumpQuestionDuringPull(tester);
    await answerPull(tester, [_nine, _ten]);
    clearInteractions(getUpcomingBookings);

    // Left of the dialog, from the app bar down.
    await tester.dragFrom(const Offset(8, 80), const Offset(0, 400));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    verifyNever(() => getUpcomingBookings());
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.text(_question), findsOneWidget);
  });

  testWidgets('a tap beside the question is a no: nothing is sent', (
    tester,
  ) async {
    await pumpQuestionDuringPull(tester);
    await answerPull(tester, [_ten, _eleven]);

    await tester.tapAt(const Offset(8, 80));
    await tester.pumpAndSettle();

    expect(find.text(_question), findsNothing);
    verifyNever(() => rescheduleBooking(any(), any()));
    expect(find.text(_elevenText), findsOneWidget);
  });
}
