import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/app/widgets/problem_note.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/upcoming_booking.dart';
import 'package:booking_app/features/booking/presentation/cubit/my_bookings_cubit.dart';
import 'package:booking_app/features/booking/presentation/pages/my_bookings_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockMyBookingsCubit extends MockCubit<MyBookingsState>
    implements MyBookingsCubit {}

/// A Tuesday afternoon.
final _wash = Booking(
  id: 'bkg-1',
  serviceId: 'svc-1',
  start: DateTime(2026, 12, 8, 14, 30),
);
final _other = Booking(
  id: 'bkg-2',
  serviceId: 'svc-gone',
  start: DateTime(2026, 12, 9, 9),
);
final _bookings = [
  UpcomingBooking(booking: _wash, serviceName: 'Wash'),
  UpcomingBooking(booking: _other),
];

void main() {
  late _MockMyBookingsCubit cubit;
  late int browseCalls;
  late List<String> rescheduled;

  setUpAll(() => registerFallbackValue(_wash));

  setUp(() {
    cubit = _MockMyBookingsCubit();
    browseCalls = 0;
    rescheduled = [];
    when(() => cubit.cancel(any())).thenAnswer((_) async {});
  });

  Future<void> pumpPage(
    WidgetTester tester,
    MyBookingsState state, {
    Locale locale = const Locale('en'),
  }) {
    when(() => cubit.state).thenReturn(state);
    return tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: BlocProvider<MyBookingsCubit>.value(
          value: cubit,
          child: MyBookingsPage(
            onBrowseServices: () => browseCalls++,
            onReschedule: rescheduled.add,
          ),
        ),
      ),
    );
  }

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpPage(tester, const MyBookingsLoading());

    expect(find.widgetWithText(AppBar, 'My bookings'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows service, day and time of each booking', (tester) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings));

    expect(find.text('Wash'), findsOneWidget);
    expect(
      find.text('Tuesday, December 8, 2026, 2:30\u202fPM'),
      findsOneWidget,
    );
    expect(find.text('Booked service'), findsOneWidget);
    expect(
      find.text('Wednesday, December 9, 2026, 9:00\u202fAM'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Cancel'), findsNWidgets(2));
    expect(find.widgetWithText(TextButton, 'Move'), findsNWidgets(2));
  });

  testWidgets('reports the id of the booking the customer wants to move', (
    tester,
  ) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings));

    await tester.tap(find.widgetWithText(TextButton, 'Move').last);

    expect(rescheduled, ['bkg-2']);
    verifyNever(() => cubit.cancel(any()));
  });

  testWidgets('reports the same id after the booking got another time in the '
      'list', (tester) async {
    final states = StreamController<MyBookingsState>();
    addTearDown(states.close);
    whenListen(cubit, states.stream, initialState: MyBookingsLoaded(_bookings));
    await tester.pumpWidget(
      localizedApp(
        home: BlocProvider<MyBookingsCubit>.value(
          value: cubit,
          child: MyBookingsPage(
            onBrowseServices: () {},
            onReschedule: rescheduled.add,
          ),
        ),
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, 'Move').first);

    // Moved on another device: same booking, a day later, now second.
    final moved = Booking(
      id: 'bkg-1',
      serviceId: 'svc-1',
      start: DateTime(2026, 12, 9, 14, 30),
    );
    states.add(
      MyBookingsLoaded([
        UpcomingBooking(booking: _other),
        UpcomingBooking(booking: moved, serviceName: 'Wash'),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Wednesday, December 9, 2026, 2:30\u202fPM'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Move').last);

    expect(rescheduled, ['bkg-1', 'bkg-1']);
  });

  testWidgets('keeps both buttons on screen at a narrow width and a large '
      'font', (tester) async {
    tester.view.physicalSize = const Size(280, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(() => cubit.state).thenReturn(MyBookingsLoaded(_bookings));

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(280, 600),
          textScaler: TextScaler.linear(2),
        ),
        child: localizedApp(
          locale: const Locale('de'),
          home: BlocProvider<MyBookingsCubit>.value(
            value: cubit,
            child: MyBookingsPage(
              onBrowseServices: () {},
              onReschedule: rescheduled.add,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(TextButton, 'Verlegen'), findsNWidgets(2));
    expect(find.widgetWithText(TextButton, 'Stornieren'), findsNWidgets(2));
  });

  testWidgets('offers the catalogue when there is no booking', (tester) async {
    await pumpPage(tester, const MyBookingsLoaded([]));
    expect(find.text('You have no upcoming bookings.'), findsOneWidget);

    await tester.tap(find.text('Browse services'));

    expect(browseCalls, 1);
  });

  testWidgets('says that a cancellation made offline will be sent', (
    tester,
  ) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings, unsentCancellations: 1));

    expect(
      find.text(
        'Cancelled. This will be sent as soon as you are online again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Wash'), findsOneWidget);
  });

  testWidgets('counts several unsent cancellations', (tester) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings, unsentCancellations: 3));

    expect(
      find.text(
        '3 cancellations will be sent as soon as you are online again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows the note about unsent cancellations instead of "no '
      'bookings" when the last booking was cancelled offline', (tester) async {
    await pumpPage(tester, const MyBookingsLoaded([], unsentCancellations: 1));

    expect(
      find.text(
        'Cancelled. This will be sent as soon as you are online again.',
      ),
      findsOneWidget,
    );
    expect(find.text('You have no upcoming bookings.'), findsNothing);
  });

  group('cancellations that wait for a busy server', () {
    testWidgets('are not said to wait for the customer to be online', (
      tester,
    ) async {
      when(() => cubit.sendUnsent()).thenAnswer((_) async {});
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
      );

      expect(
        find.text(
          'Cancelled. The server is busy right now; this will be sent as '
          'soon as it has time again.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('online again'), findsNothing);
      // The customer may still ask for another try.
      await tester.tap(find.text('Try again'));
      verify(() => cubit.sendUnsent()).called(1);
    });

    testWidgets('are counted', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 3,
          unsentBackendBusy: true,
        ),
      );

      expect(
        find.text(
          '3 cancellations will be sent as soon as the server has time '
          'again. It is busy right now.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('are named below the note about the saved copy, which has '
        'the one "Try again"', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
          savedAt: DateTime(2026, 12, 7, 18, 5),
          backendBusy: true,
        ),
      );

      expect(
        find.textContaining('this will be sent as soon as it has time'),
        findsOneWidget,
      );
      expect(find.textContaining('online again'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('are named in German', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          unsentBackendBusy: true,
        ),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          'Storniert. Der Server ist gerade ausgelastet; die Stornierung '
          'wird gesendet, sobald er wieder Zeit hat.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('are counted in German', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 2,
          unsentBackendBusy: true,
        ),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          '2 Stornierungen werden gesendet, sobald der Server wieder Zeit '
          'hat. Er ist gerade ausgelastet.',
        ),
        findsOneWidget,
      );
    });
  });

  group('"Try again" on the note about unsent cancellations', () {
    final retry = find.widgetWithText(TextButton, 'Try again');

    testWidgets('sends them without loading the list again', (tester) async {
      when(() => cubit.sendUnsent()).thenAnswer((_) async {});
      await pumpPage(
        tester,
        MyBookingsLoaded(_bookings, unsentCancellations: 1),
      );

      await tester.tap(retry);

      verify(() => cubit.sendUnsent()).called(1);
      verifyNever(() => cubit.load(retryNow: any(named: 'retryNow')));
    });

    testWidgets('is locked with every other button while they are sent', (
      tester,
    ) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          isSendingUnsent: true,
        ),
      );

      final buttons = tester.widgetList<TextButton>(find.byType(TextButton));
      // "Try again", and "Move" and "Cancel" of two bookings.
      expect(buttons, hasLength(5));
      expect(buttons.every((button) => button.onPressed == null), isTrue);
      await tester.tap(retry);
      verifyNever(() => cubit.sendUnsent());
    });

    testWidgets('is locked while a booking is being cancelled', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          cancellingId: 'bkg-1',
        ),
      );

      await tester.tap(retry);

      verifyNever(() => cubit.sendUnsent());
    });

    testWidgets('is left to the note above when the list is a saved copy: '
        'one button, and it loads', (tester) async {
      when(() => cubit.load(retryNow: any(named: 'retryNow')))
          .thenAnswer((_) async {});
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _bookings,
          unsentCancellations: 1,
          savedAt: DateTime(2026, 12, 7, 18, 5),
        ),
      );
      expect(retry, findsOneWidget);

      await tester.tap(retry);

      verify(() => cubit.load(retryNow: true)).called(1);
      verifyNever(() => cubit.sendUnsent());
    });
  });

  testWidgets('says nothing about unsent cancellations when there are none', (
    tester,
  ) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings));

    expect(find.byIcon(Icons.cloud_off), findsNothing);
  });

  testWidgets('offers a retry when loading failed', (tester) async {
    when(() => cubit.load(retryNow: any(named: 'retryNow')))
        .thenAnswer((_) async {});
    await pumpPage(tester, const MyBookingsFailure());
    expect(find.text('Your bookings could not be loaded.'), findsOneWidget);

    await tester.tap(find.text('Try again'));

    verify(() => cubit.load(retryNow: true)).called(1);
  });

  testWidgets('asks before cancelling and cancels on confirmation', (
    tester,
  ) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings));

    await tester.tap(find.widgetWithText(TextButton, 'Cancel').first);
    await tester.pumpAndSettle();
    expect(find.text('Cancel this booking?'), findsOneWidget);
    expect(
      find.text('Wash\nTuesday, December 8, 2026, 2:30\u202fPM'),
      findsOneWidget,
    );
    verifyNever(() => cubit.cancel(any()));

    await tester.tap(find.text('Cancel booking'));
    await tester.pumpAndSettle();

    expect(find.text('Cancel this booking?'), findsNothing);
    verify(() => cubit.cancel(_wash)).called(1);
  });

  testWidgets('keeps the booking when the customer changes their mind', (
    tester,
  ) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings));

    await tester.tap(find.widgetWithText(TextButton, 'Cancel').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep booking'));
    await tester.pumpAndSettle();

    expect(find.text('Cancel this booking?'), findsNothing);
    verifyNever(() => cubit.cancel(any()));
  });

  testWidgets('shows progress on the booking that is being cancelled and '
      'locks every button', (tester) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings, cancellingId: 'bkg-1'));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final buttons = tester.widgetList<TextButton>(find.byType(TextButton));
    expect(buttons, hasLength(4));
    expect(buttons.every((button) => button.onPressed == null), isTrue);
  });

  testWidgets('says when it is too late to cancel', (tester) async {
    await pumpPage(
      tester,
      MyBookingsLoaded(_bookings, cancelProblem: CancelProblem.tooLate),
    );

    expect(
      find.text('Bookings can be cancelled up to 2 hours before they start.'),
      findsOneWidget,
    );
    expect(find.text('Wash'), findsOneWidget);
  });

  testWidgets('says when cancelling failed', (tester) async {
    await pumpPage(
      tester,
      MyBookingsLoaded(_bookings, cancelProblem: CancelProblem.failed),
    );

    expect(find.text('The booking could not be cancelled.'), findsOneWidget);
  });

  testWidgets('says a problem in the shared note, above the bookings', (
    tester,
  ) async {
    await pumpPage(
      tester,
      MyBookingsLoaded(_bookings, cancelProblem: CancelProblem.failed),
    );

    final note = find.widgetWithText(
      ProblemNote,
      'The booking could not be cancelled.',
    );
    expect(note, findsOneWidget);
    expect(
      tester.getBottomLeft(note).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.text('Wash')).dy),
    );
  });

  testWidgets('shows no problem note when nothing went wrong', (tester) async {
    await pumpPage(tester, MyBookingsLoaded(_bookings));

    expect(find.byType(ProblemNote), findsNothing);
  });

  testWidgets('translates the note about unsent cancellations to German', (
    tester,
  ) async {
    await pumpPage(
      tester,
      MyBookingsLoaded(_bookings, unsentCancellations: 1),
      locale: const Locale('de'),
    );
    expect(
      find.text(
        'Storniert. Die Stornierung wird gesendet, sobald wieder eine '
        'Verbindung besteht.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('counts unsent cancellations in German', (tester) async {
    await pumpPage(
      tester,
      MyBookingsLoaded(_bookings, unsentCancellations: 2),
      locale: const Locale('de'),
    );

    expect(
      find.text(
        '2 Stornierungen werden gesendet, sobald wieder eine Verbindung '
        'besteht.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('is translated to German', (tester) async {
    await pumpPage(
      tester,
      MyBookingsLoaded(_bookings, cancelProblem: CancelProblem.tooLate),
      locale: const Locale('de'),
    );

    expect(find.widgetWithText(AppBar, 'Meine Buchungen'), findsOneWidget);
    expect(find.text('Dienstag, 8. Dezember 2026, 14:30 Uhr'), findsOneWidget);
    expect(find.text('Gebuchte Leistung'), findsOneWidget);
    expect(
      find.text('Buchungen können bis 2 Stunden vor Beginn storniert werden.'),
      findsOneWidget,
    );

    expect(find.widgetWithText(TextButton, 'Verlegen'), findsNWidgets(2));

    await tester.tap(find.widgetWithText(TextButton, 'Stornieren').first);
    await tester.pumpAndSettle();

    expect(find.text('Diese Buchung stornieren?'), findsOneWidget);
    expect(find.text('Buchung behalten'), findsOneWidget);
    expect(find.text('Buchung stornieren'), findsOneWidget);
  });

  group('without a connection', () {
    // A Monday evening.
    final savedAt = DateTime(2026, 12, 7, 18, 5);

    testWidgets('says from when the bookings are', (tester) async {
      await pumpPage(tester, MyBookingsLoaded(_bookings, savedAt: savedAt));

      expect(
        find.text(
          'No connection. These are your bookings as of Mon, Dec 7, 6:05\u202fPM.',
        ),
        findsOneWidget,
      );
      expect(find.text('Wash'), findsOneWidget);
    });

    testWidgets('says so in German', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(_bookings, savedAt: savedAt),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          'Keine Verbindung. Stand der Buchungen: Mo., 7. Dez., 18:05 Uhr.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a busy server is not called a missing connection', (
      tester,
    ) async {
      when(() => cubit.load(retryNow: any(named: 'retryNow')))
          .thenAnswer((_) async {});
      await pumpPage(
        tester,
        MyBookingsLoaded(_bookings, savedAt: savedAt, backendBusy: true),
      );

      expect(
        find.text(
          'The server is busy right now. These are your bookings as of '
          'Mon, Dec 7, 6:05\u202fPM.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('No connection'), findsNothing);
      expect(find.text('Wash'), findsOneWidget);

      // Same button; whether a request goes out is for the repository.
      await tester.tap(find.widgetWithText(TextButton, 'Try again'));
      verify(() => cubit.load(retryNow: true)).called(1);
    });

    testWidgets('says so in German as well', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(_bookings, savedAt: savedAt, backendBusy: true),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          'Der Server ist gerade ausgelastet. Stand der Buchungen: '
          'Mo., 7. Dez., 18:05 Uhr.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Keine Verbindung'), findsNothing);
    });

    testWidgets('loads again on "Try again"', (tester) async {
      when(() => cubit.load(retryNow: any(named: 'retryNow')))
          .thenAnswer((_) async {});
      await pumpPage(tester, MyBookingsLoaded(_bookings, savedAt: savedAt));

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      // A tap, so cancellations that are not due yet are tried as well.
      verify(() => cubit.load(retryNow: true)).called(1);
    });

    testWidgets('does not load again while a booking is being cancelled', (
      tester,
    ) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(_bookings, savedAt: savedAt, cancellingId: 'bkg-1'),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      verifyNever(() => cubit.load(retryNow: any(named: 'retryNow')));
    });

    testWidgets('does not claim there are no bookings when the copy is empty', (
      tester,
    ) async {
      await pumpPage(tester, MyBookingsLoaded(const [], savedAt: savedAt));

      expect(find.textContaining('No connection.'), findsOneWidget);
      expect(find.text('Browse services'), findsNothing);
    });
  });
}
