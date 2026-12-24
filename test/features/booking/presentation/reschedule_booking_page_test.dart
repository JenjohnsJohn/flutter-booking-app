import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/app/widgets/problem_note.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/entities/upcoming_booking.dart';
import 'package:booking_app/features/booking/presentation/cubit/reschedule_booking_cubit.dart';
import 'package:booking_app/features/booking/presentation/pages/reschedule_booking_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockRescheduleBookingCubit extends MockCubit<RescheduleBookingState>
    implements RescheduleBookingCubit {}

/// A Tuesday afternoon.
final _wash = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 8, 14, 30),
);
final _wednesdayNine = TimeSlot(start: DateTime(2026, 12, 9, 9));
final _wednesdayTen = TimeSlot(start: DateTime(2026, 12, 9, 10));

RescheduleBookingReady _ready({
  String? serviceName = 'Wash',
  List<TimeSlot>? slots,
  DateTime? slotsSavedAt,
  bool slotsBackendBusy = false,
  DateTime? movingTo,
  RescheduleProblem? problem,
}) => RescheduleBookingReady(
  upcoming: UpcomingBooking(booking: _wash, serviceName: serviceName),
  slots: slots ?? [_wednesdayNine, _wednesdayTen],
  slotsSavedAt: slotsSavedAt,
  slotsBackendBusy: slotsBackendBusy,
  movingTo: movingTo,
  problem: problem,
);

void main() {
  late _MockRescheduleBookingCubit cubit;
  late int doneCalls;
  late int backCalls;

  setUpAll(() => registerFallbackValue(_wednesdayNine));

  setUp(() {
    cubit = _MockRescheduleBookingCubit();
    doneCalls = 0;
    backCalls = 0;
    when(() => cubit.reschedule(any())).thenAnswer((_) async {});
  });

  Future<void> pumpPage(
    WidgetTester tester,
    RescheduleBookingState state, {
    Locale locale = const Locale('en'),
  }) {
    when(() => cubit.state).thenReturn(state);
    return tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: BlocProvider<RescheduleBookingCubit>.value(
          value: cubit,
          child: RescheduleBookingPage(
            bookingId: 'bkg-1',
            onDone: () => doneCalls++,
            onBackToBookings: () => backCalls++,
          ),
        ),
      ),
    );
  }

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpPage(tester, const RescheduleBookingLoading());

    expect(find.widgetWithText(AppBar, 'Move booking'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows the booking as it is and the times it can move to', (
    tester,
  ) async {
    await pumpPage(tester, _ready());

    expect(find.text('Wash'), findsOneWidget);
    expect(
      find.text('Current time: Tuesday, December 8, 2026, 2:30\u202fPM'),
      findsOneWidget,
    );
    expect(find.text('Wednesday, December 9, 2026'), findsOneWidget);
    expect(find.text('9:00\u202fAM'), findsOneWidget);
    expect(find.text('10:00\u202fAM'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('falls back to a neutral label without a service name', (
    tester,
  ) async {
    await pumpPage(tester, _ready(serviceName: null));

    expect(find.text('Booked service'), findsOneWidget);
  });

  testWidgets('asks before moving and moves on confirmation', (tester) async {
    await pumpPage(tester, _ready());

    await tester.tap(find.text('10:00\u202fAM'));
    await tester.pumpAndSettle();
    expect(find.text('Move the booking to this time?'), findsOneWidget);
    expect(
      find.text('Wednesday, December 9, 2026, 10:00\u202fAM'),
      findsOneWidget,
    );
    verifyNever(() => cubit.reschedule(any()));

    await tester.tap(find.widgetWithText(FilledButton, 'Move booking'));
    await tester.pumpAndSettle();

    expect(find.text('Move the booking to this time?'), findsNothing);
    verify(() => cubit.reschedule(_wednesdayTen)).called(1);
  });

  testWidgets('keeps the time when the customer changes their mind', (
    tester,
  ) async {
    await pumpPage(tester, _ready());

    await tester.tap(find.text('10:00\u202fAM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep current time'));
    await tester.pumpAndSettle();

    expect(find.text('Move the booking to this time?'), findsNothing);
    verifyNever(() => cubit.reschedule(any()));
  });

  testWidgets('shows progress and locks the list while moving', (tester) async {
    await pumpPage(tester, _ready(movingTo: _wednesdayTen.start));

    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await tester.tap(find.text('9:00\u202fAM'));
    await tester.pump();

    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final (problem, message) in [
    (
      RescheduleProblem.slotUnavailable,
      'That time is no longer available. Please choose another one.',
    ),
    (
      RescheduleProblem.tooLate,
      'Bookings can be moved up to 2 hours before they start.',
    ),
    (RescheduleProblem.failed, 'The booking could not be moved.'),
  ]) {
    testWidgets('says why the last attempt did not go through: '
        '${problem.name}', (tester) async {
      await pumpPage(tester, _ready(problem: problem));

      expect(find.widgetWithText(ProblemNote, message), findsOneWidget);
      expect(find.text('9:00\u202fAM'), findsOneWidget);
    });
  }

  testWidgets('shows no problem note before anything went wrong', (
    tester,
  ) async {
    await pumpPage(tester, _ready());

    expect(find.byType(ProblemNote), findsNothing);
  });

  testWidgets('says when no other time is free', (tester) async {
    await pumpPage(tester, _ready(slots: []));

    expect(find.text('Wash'), findsOneWidget);
    expect(find.text('No free times in the next 7 days.'), findsOneWidget);
  });

  testWidgets('shows the new time once the booking was moved', (tester) async {
    await pumpPage(
      tester,
      RescheduleBookingDone(
        Booking(id: 'bkg-1', serviceId: 'svc-1', start: _wednesdayTen.start),
      ),
    );
    expect(find.text('Your booking was moved.'), findsOneWidget);
    expect(
      find.text('Wednesday, December 9, 2026, 10:00\u202fAM'),
      findsOneWidget,
    );

    await tester.tap(find.text('Done'));

    expect(doneCalls, 1);
  });

  testWidgets('leads to my bookings when the booking cannot be changed', (
    tester,
  ) async {
    await pumpPage(tester, const RescheduleBookingNotFound());
    expect(find.text('This booking can no longer be changed.'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'My bookings'));

    expect(backCalls, 1);
  });

  testWidgets('offers a retry when loading failed', (tester) async {
    when(() => cubit.load(any())).thenAnswer((_) async {});
    await pumpPage(tester, const RescheduleBookingLoadFailure());
    expect(find.text('The booking could not be loaded.'), findsOneWidget);

    await tester.tap(find.text('Try again'));

    verify(() => cubit.load('bkg-1')).called(1);
  });

  group('without a connection', () {
    // A Monday evening.
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    testWidgets('says from when the times are, above the list', (tester) async {
      await pumpPage(tester, _ready(slotsSavedAt: savedAt));

      expect(
        find.text(
          'No connection. These times were free on Mon, Dec 7, '
          '6:05\u202fPM; some may be taken by now.',
        ),
        findsOneWidget,
      );
      expect(find.text('10:00\u202fAM'), findsOneWidget);
    });

    testWidgets('a busy server is not called a missing connection', (
      tester,
    ) async {
      await pumpPage(
        tester,
        _ready(slotsSavedAt: savedAt, slotsBackendBusy: true),
      );

      expect(
        find.text(
          'The server is busy right now. These times were free on '
          'Mon, Dec 7, 6:05\u202fPM; some may be taken by now.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('No connection'), findsNothing);
      expect(find.text('10:00\u202fAM'), findsOneWidget);
    });

    testWidgets('loads the booking again on "Try again"', (tester) async {
      when(() => cubit.load(any())).thenAnswer((_) async {});
      await pumpPage(tester, _ready(slotsSavedAt: savedAt));

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      verify(() => cubit.load('bkg-1')).called(1);
    });

    testWidgets('does not load again while the booking is being moved', (
      tester,
    ) async {
      await pumpPage(
        tester,
        _ready(slotsSavedAt: savedAt, movingTo: _wednesdayTen.start),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      verifyNever(() => cubit.load(any()));
    });

    testWidgets('shows no note when the times are fresh', (tester) async {
      await pumpPage(tester, _ready());

      expect(find.byIcon(Icons.cloud_off), findsNothing);
    });
  });

  testWidgets('is translated to German', (tester) async {
    await pumpPage(
      tester,
      _ready(problem: RescheduleProblem.tooLate),
      locale: const Locale('de'),
    );

    expect(find.widgetWithText(AppBar, 'Buchung verlegen'), findsOneWidget);
    expect(
      find.text('Bisheriger Termin: Dienstag, 8. Dezember 2026, 14:30 Uhr'),
      findsOneWidget,
    );
    expect(
      find.text('Buchungen können bis 2 Stunden vor Beginn verlegt werden.'),
      findsOneWidget,
    );

    await tester.tap(find.text('10:00'));
    await tester.pumpAndSettle();

    expect(find.text('Buchung auf diesen Termin verlegen?'), findsOneWidget);
    expect(find.text('Mittwoch, 9. Dezember 2026, 10:00 Uhr'), findsOneWidget);
    expect(find.text('Termin behalten'), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Buchung verlegen'),
      findsOneWidget,
    );
  });

  testWidgets('goes back to the top when a move did not go through', (
    tester,
  ) async {
    // Two days of times: more than a screen holds.
    final many = [
      for (var i = 0; i < 40; i++)
        TimeSlot(
          start: DateTime(2026, 12, 9, 8).add(Duration(minutes: 30 * i)),
        ),
    ];
    final states = StreamController<RescheduleBookingState>();
    addTearDown(states.close);
    whenListen(cubit, states.stream, initialState: _ready(slots: many));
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
    // Far down the list, the booking is out of sight.
    final list = tester.state<ScrollableState>(find.byType(Scrollable));
    list.position.jumpTo(list.position.maxScrollExtent);
    await tester.pump();
    expect(find.text('Wash'), findsNothing);

    states.add(_ready(slots: many, problem: RescheduleProblem.slotUnavailable));
    await tester.pumpAndSettle();

    expect(list.position.pixels, 0);
    expect(
      find.text('That time is no longer available. Please choose another one.'),
      findsOneWidget,
    );
  });

  testWidgets('the booking and the note scroll away with the times', (
    tester,
  ) async {
    final many = [
      for (var i = 0; i < 40; i++)
        TimeSlot(
          start: DateTime(2026, 12, 9, 8).add(Duration(minutes: 30 * i)),
        ),
    ];
    await pumpPage(
      tester,
      _ready(slots: many, slotsSavedAt: DateTime(2026, 12, 7, 18, 5)),
    );
    expect(find.text('Wash'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.drag(find.byType(Scrollable), const Offset(0, -3000));
    await tester.pump();

    expect(find.text('Wash'), findsNothing);
    expect(find.text('Try again'), findsNothing);
  });
}
