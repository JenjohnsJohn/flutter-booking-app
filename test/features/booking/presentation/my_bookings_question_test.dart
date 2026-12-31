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
import 'package:booking_app/features/booking/presentation/pages/my_bookings_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

// The question "Cancel this booking?" and a pull on the list under it. A
// finger cannot pull while the question is open, but a pull can still be
// out when "Cancel" is tapped: its answer then arrives under the question,
// and the row the question was asked about may have changed or gone. The
// page runs with its real cubit and the real rule for cancelling here,
// because what matters is what the three do together.

class _MockGetUpcomingBookings extends Mock implements GetUpcomingBookings {}

class _MockBookingRepository extends Mock implements BookingRepository {}

class _MockSendUnsentCancellations extends Mock
    implements SendUnsentCancellations {}

class _MockWatchUnsentCancellations extends Mock
    implements WatchUnsentCancellations {}

// Tuesday noon. A booking can be cancelled up to two hours before it
// starts, so until 2 PM for one at 4 PM.
final _now = DateTime(2026, 12, 8, 12);

Booking _washAt(DateTime start) =>
    Booking(id: 'bkg-1', serviceId: 'svc-1', start: start);

UpcomingBooking _listed(Booking booking) =>
    UpcomingBooking(booking: booking, serviceName: 'Wash');

final _wash = _washAt(DateTime(2026, 12, 9, 10));
// The same booking after someone moved it: to the Friday, and to one
// hour from now, which is too close to cancel.
final _washFriday = _washAt(DateTime(2026, 12, 11, 9));
final _washInAnHour = _washAt(DateTime(2026, 12, 8, 13));
final _valet = UpcomingBooking(
  booking: Booking(
    id: 'bkg-2',
    serviceId: 'svc-2',
    start: DateTime(2026, 12, 10, 14),
  ),
  serviceName: 'Full valet',
);

const _question = 'Cancel this booking?';
const _wednesday = 'Wednesday, December 9, 2026, 10:00\u202fAM';
const _friday = 'Friday, December 11, 2026, 9:00\u202fAM';
const _inAnHour = 'Tuesday, December 8, 2026, 1:00\u202fPM';
const _tooLate = 'Bookings can be cancelled up to 2 hours before they start.';
const _noBookings = 'You have no upcoming bookings.';

void main() {
  late _MockGetUpcomingBookings getUpcomingBookings;
  late _MockBookingRepository repository;
  late _MockSendUnsentCancellations sendUnsentCancellations;
  late StreamController<int> unsentChanges;
  late MyBookingsCubit cubit;
  // What the pull is still waiting for. Made in the test body: a future
  // completes in the zone it was made in, and only the body runs in the
  // zone the tester pumps.
  late Completer<UpcomingBookings> bookings;

  setUp(() {
    getUpcomingBookings = _MockGetUpcomingBookings();
    repository = _MockBookingRepository();
    when(() => repository.cancel(any()))
        .thenAnswer((_) async => CancelOutcome.confirmed);
    sendUnsentCancellations = _MockSendUnsentCancellations();
    when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
        .thenAnswer((_) async => UnsentCancellations.none);
    final watchUnsentCancellations = _MockWatchUnsentCancellations();
    unsentChanges = StreamController<int>.broadcast();
    when(() => watchUnsentCancellations())
        .thenAnswer((_) => unsentChanges.stream);
    cubit = MyBookingsCubit(
      getUpcomingBookings,
      CancelBooking(repository, now: () => _now),
      sendUnsentCancellations,
      watchUnsentCancellations,
    );
  });

  tearDown(() async {
    await cubit.close();
    await unsentChanges.close();
  });

  /// "My bookings" with [first] and the valet on it, a pull that is still
  /// out and the question for [first] open above it.
  Future<void> pumpQuestionDuringPull(
    WidgetTester tester, {
    Booking? first,
  }) async {
    when(() => getUpcomingBookings()).thenAnswer(
      (_) async => UpcomingBookings([_listed(first ?? _wash), _valet]),
    );
    await tester.pumpWidget(
      localizedApp(
        home: BlocProvider<MyBookingsCubit>.value(
          value: cubit,
          child: MyBookingsPage(onBrowseServices: () {}, onReschedule: (_) {}),
        ),
      ),
    );
    unawaited(cubit.load());
    await tester.pump();
    await tester.pump();
    expect(find.text('Wash'), findsOneWidget);

    // From here on the backend takes its time.
    bookings = Completer<UpcomingBookings>();
    when(() => getUpcomingBookings()).thenAnswer((_) => bookings.future);
    clearInteractions(getUpcomingBookings);

    await tester.drag(find.text('Wash'), const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    verify(() => getUpcomingBookings()).called(1);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);

    // The first "Cancel" is the one of the wash.
    await tester.tap(find.text('Cancel').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(_question), findsOneWidget);
  }

  /// The pull gets its answer: [list] is what is booked now.
  Future<void> answerPull(
    WidgetTester tester,
    List<UpcomingBooking> list, {
    DateTime? savedAt,
  }) async {
    bookings.complete(UpcomingBookings(list, savedAt: savedAt));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Finder inQuestion(Finder what) =>
      find.descendant(of: find.byType(AlertDialog), matching: what);

  Finder onPage(Finder what) =>
      find.descendant(of: find.byType(MyBookingsPage), matching: what);

  Future<void> answerQuestion(WidgetTester tester, String label) async {
    await tester.tap(inQuestion(find.text(label)));
    await tester.pumpAndSettle();
  }

  testWidgets('the question stays when the pull answers under it, and '
      '"Cancel booking" then cancels the booking once', (tester) async {
    await pumpQuestionDuringPull(tester);

    await answerPull(tester, [_listed(_wash), _valet]);

    expect(find.text(_question), findsOneWidget);
    expect(inQuestion(find.text('Wash\n$_wednesday')), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    verifyNever(() => repository.cancel(any()));

    await answerQuestion(tester, 'Cancel booking');

    verify(() => repository.cancel('bkg-1')).called(1);
    expect(find.text(_question), findsNothing);
    expect(find.text('Wash'), findsNothing);
    expect(find.text('Full valet'), findsOneWidget);
    expect(cubit.state, MyBookingsLoaded([_valet]));
  });

  testWidgets('a booking that was moved under the question is cancelled '
      'all the same', (tester) async {
    await pumpQuestionDuringPull(tester);

    // Moved on another device while the question was open.
    await answerPull(tester, [_valet, _listed(_washFriday)]);
    expect(onPage(find.text(_friday)), findsOneWidget);
    // The question still says what was on the row that was tapped.
    expect(inQuestion(find.text('Wash\n$_wednesday')), findsOneWidget);

    await answerQuestion(tester, 'Cancel booking');

    verify(() => repository.cancel('bkg-1')).called(1);
    expect(cubit.state, MyBookingsLoaded([_valet]));
    expect(find.text(_tooLate), findsNothing);
  });

  testWidgets('a booking that was moved to less than two hours from now '
      'is not cancelled: the rule looks at the start it has now', (
    tester,
  ) async {
    await pumpQuestionDuringPull(tester);

    await answerPull(tester, [_listed(_washInAnHour), _valet]);
    expect(onPage(find.text(_inAnHour)), findsOneWidget);

    await answerQuestion(tester, 'Cancel booking');

    verifyNever(() => repository.cancel(any()));
    expect(find.text(_tooLate), findsOneWidget);
    expect(find.text('Wash'), findsOneWidget);
    expect(
      cubit.state,
      MyBookingsLoaded([
        _listed(_washInAnHour),
        _valet,
      ], cancelProblem: CancelProblem.tooLate),
    );
  });

  testWidgets('a booking that was too close to cancel and was moved away '
      'under the question is cancelled', (tester) async {
    await pumpQuestionDuringPull(tester, first: _washInAnHour);
    expect(inQuestion(find.text('Wash\n$_inAnHour')), findsOneWidget);

    await answerPull(tester, [_valet, _listed(_washFriday)]);
    await answerQuestion(tester, 'Cancel booking');

    verify(() => repository.cancel('bkg-1')).called(1);
    expect(find.text(_tooLate), findsNothing);
    expect(cubit.state, MyBookingsLoaded([_valet]));
  });

  testWidgets('a booking that is gone when the pull answers: the question '
      'stays, and "Cancel booking" sends nothing', (tester) async {
    await pumpQuestionDuringPull(tester);

    // Cancelled on another device.
    await answerPull(tester, [_valet]);
    expect(find.text('Wash'), findsNothing);
    // The question is not taken away from under the finger.
    expect(find.text(_question), findsOneWidget);

    await answerQuestion(tester, 'Cancel booking');

    verifyNever(() => repository.cancel(any()));
    expect(find.text(_question), findsNothing);
    expect(cubit.state, MyBookingsLoaded([_valet]));
    // Nothing is waiting and nothing went wrong: no note.
    expect(find.text('The booking could not be cancelled.'), findsNothing);
    expect(find.textContaining('as soon as you are online'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last bookings are gone when the pull answers: "Cancel '
      'booking" over the empty page sends nothing and throws nothing', (
    tester,
  ) async {
    await pumpQuestionDuringPull(tester);

    // The row the question was opened from is not on screen any more.
    await answerPull(tester, []);
    expect(find.text(_noBookings), findsOneWidget);
    expect(find.text(_question), findsOneWidget);

    await answerQuestion(tester, 'Cancel booking');

    verifyNever(() => repository.cancel(any()));
    expect(find.text(_noBookings), findsOneWidget);
    expect(cubit.state, const MyBookingsLoaded([]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Keep booking" after the pull answered sends nothing and '
      'leaves the new list', (tester) async {
    await pumpQuestionDuringPull(tester);
    await answerPull(tester, [_valet, _listed(_washFriday)]);

    await answerQuestion(tester, 'Keep booking');

    verifyNever(() => repository.cancel(any()));
    expect(find.text(_question), findsNothing);
    expect(cubit.state, MyBookingsLoaded([_valet, _listed(_washFriday)]));
    expect(find.text(_friday), findsOneWidget);
  });

  testWidgets('"Cancel booking" while the pull is still out: the booking '
      'is cancelled, and the late answer of the pull does not bring it '
      'back', (tester) async {
    final cancelled = Completer<CancelOutcome>();
    when(() => repository.cancel(any())).thenAnswer((_) => cancelled.future);
    await pumpQuestionDuringPull(tester);

    await tester.tap(inQuestion(find.text('Cancel booking')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    verify(() => repository.cancel('bkg-1')).called(1);
    expect((cubit.state as MyBookingsLoaded).cancellingId, 'bkg-1');

    // The pull answers while the cancellation is on its way, with a list
    // from before it.
    await answerPull(tester, [_listed(_wash), _valet]);
    expect((cubit.state as MyBookingsLoaded).cancellingId, 'bkg-1');

    cancelled.complete(CancelOutcome.confirmed);
    await tester.pumpAndSettle();

    expect(cubit.state, MyBookingsLoaded([_valet]));
    expect(find.text('Wash'), findsNothing);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    // No second request: the list is the one without the wash.
    verifyNoMoreInteractions(getUpcomingBookings);
  });

  testWidgets('the pull fails under the question: the question and the '
      'list stay, and the booking is still cancelled', (tester) async {
    await pumpQuestionDuringPull(tester);

    bookings.completeError(const BookingException('no connection'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(_question), findsOneWidget);
    expect(find.text('Full valet'), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);

    await answerQuestion(tester, 'Cancel booking');

    verify(() => repository.cancel('bkg-1')).called(1);
    expect(cubit.state, MyBookingsLoaded([_valet]));
  });

  testWidgets('a saved copy arrives under the question: the cancellation '
      'is kept for later and the page says both', (tester) async {
    when(() => repository.cancel(any()))
        .thenAnswer((_) async => CancelOutcome.waitingForConnection);
    await pumpQuestionDuringPull(tester);
    // The connection went while the pull was out.
    final savedAt = DateTime(2026, 12, 7, 18, 5);
    await answerPull(tester, [_listed(_wash), _valet], savedAt: savedAt);

    await answerQuestion(tester, 'Cancel booking');

    verify(() => repository.cancel('bkg-1')).called(1);
    expect(
      cubit.state,
      MyBookingsLoaded([_valet], unsentCancellations: 1, savedAt: savedAt),
    );
    expect(
      find.text(
        'Cancelled. This will be sent as soon as you are online again.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('No connection.'), findsOneWidget);
  });

  testWidgets('a finger drawn down beside the question pulls nothing and '
      'leaves the question open', (tester) async {
    await pumpQuestionDuringPull(tester);
    await answerPull(tester, [_listed(_wash), _valet]);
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
    await answerPull(tester, [_valet, _listed(_washFriday)]);

    await tester.tapAt(const Offset(8, 80));
    await tester.pumpAndSettle();

    expect(find.text(_question), findsNothing);
    verifyNever(() => repository.cancel(any()));
    expect(find.text('Wash'), findsOneWidget);
  });
}
