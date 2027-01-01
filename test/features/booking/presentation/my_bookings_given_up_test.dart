import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/app/widgets/problem_note.dart';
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

// A cancellation that waited on the device and was given up: the booking
// is listed again, and the list says why.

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
final _washRow = UpcomingBooking(booking: _wash, serviceName: 'Wash');
final _valetRow = UpcomingBooking(booking: _valet, serviceName: 'Full valet');
final _both = [_washRow, _valetRow];

const _one =
    'A cancellation could not be sent. The booking is in the list again '
    'and can be cancelled once more.';
const _two =
    '2 cancellations could not be sent. The bookings are in the list again '
    'and can be cancelled once more.';

void main() {
  group('the cubit', () {
    late _MockGetUpcomingBookings getUpcomingBookings;
    late _MockCancelBooking cancelBooking;
    late _MockSendUnsentCancellations sendUnsentCancellations;
    late _MockWatchUnsentCancellations watchUnsentCancellations;
    late StreamController<int> unsentChanges;
    late Completer<UnsentCancellations> pullAnswer;

    MyBookingsCubit build() => MyBookingsCubit(
      getUpcomingBookings,
      cancelBooking,
      sendUnsentCancellations,
      watchUnsentCancellations,
    );

    void sendAnswers(UnsentCancellations unsent) {
      when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
          .thenAnswer((_) async => unsent);
    }

    void backendLists(List<UpcomingBooking> bookings, {DateTime? savedAt}) {
      when(
        () => getUpcomingBookings(),
      ).thenAnswer((_) async => UpcomingBookings(bookings, savedAt: savedAt));
    }

    setUpAll(() => registerFallbackValue(_wash));

    setUp(() {
      getUpcomingBookings = _MockGetUpcomingBookings();
      cancelBooking = _MockCancelBooking();
      sendUnsentCancellations = _MockSendUnsentCancellations();
      watchUnsentCancellations = _MockWatchUnsentCancellations();
      unsentChanges = StreamController<int>.broadcast();
      addTearDown(unsentChanges.close);
      when(() => watchUnsentCancellations())
          .thenAnswer((_) => unsentChanges.stream);
      when(() => cancelBooking(any()))
          .thenAnswer((_) async => CancelOutcome.confirmed);
      backendLists(_both);
      sendAnswers(UnsentCancellations.none);
    });

    test('a loaded list names no booking by itself', () {
      expect(MyBookingsLoaded(_both).notCancelled, isEmpty);
    });

    test('two lists that differ only in the named bookings are not equal', () {
      expect(
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        isNot(MyBookingsLoaded(_both)),
      );
      expect(
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
      );
    });

    blocTest<MyBookingsCubit, MyBookingsState>(
      'load names the booking whose cancellation was given up',
      setUp: () => sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'})),
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const MyBookingsLoading(),
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'load names it next to the cancellations that still wait',
      setUp: () {
        sendAnswers(const UnsentCancellations(1, gaveUp: {'bkg-2'}));
        backendLists([_valetRow]);
      },
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const MyBookingsLoading(),
        MyBookingsLoaded(
          [_valetRow],
          unsentCancellations: 1,
          notCancelled: const {'bkg-2'},
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a given-up cancellation of a booking the backend no longer lists is '
      'not named',
      setUp: () {
        sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1', 'bkg-9'}));
        backendLists([_valetRow]);
      },
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const MyBookingsLoading(),
        MyBookingsLoaded([_valetRow]),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'the copy kept on the device counts as the list',
      setUp: () {
        sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
        backendLists(_both, savedAt: DateTime(2026, 12, 7, 18, 5));
      },
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const MyBookingsLoading(),
        MyBookingsLoaded(
          _both,
          savedAt: DateTime(2026, 12, 7, 18, 5),
          notCancelled: const {'bkg-1'},
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a pull names the booking that came back with it',
      build: build,
      seed: () => MyBookingsLoaded([_valetRow], unsentCancellations: 1),
      setUp: () => sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'})),
      act: (cubit) => cubit.refresh(),
      expect: () => [
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'a pull that gives nothing up takes the note away',
      build: build,
      seed: () => MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
      act: (cubit) => cubit.refresh(),
      expect: () => [MyBookingsLoaded(_both)],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" names the booking that came back, and keeps the note '
      'while it sends',
      build: build,
      seed: () => MyBookingsLoaded(
        [_valetRow],
        unsentCancellations: 2,
        notCancelled: const {'bkg-2'},
      ),
      setUp: () => sendAnswers(const UnsentCancellations(1, gaveUp: {'bkg-1'})),
      act: (cubit) => cubit.sendUnsent(),
      expect: () => [
        MyBookingsLoaded(
          [_valetRow],
          unsentCancellations: 2,
          notCancelled: const {'bkg-2'},
          isSendingUnsent: true,
        ),
        MyBookingsLoaded(
          _both,
          unsentCancellations: 1,
          notCancelled: const {'bkg-1', 'bkg-2'},
        ),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      '"Try again" says nothing about a booking it could not load back',
      build: build,
      seed: () => MyBookingsLoaded([_valetRow], unsentCancellations: 1),
      setUp: () {
        sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
        when(() => getUpcomingBookings())
            .thenThrow(const BookingException('no answer'));
      },
      act: (cubit) => cubit.sendUnsent(),
      expect: () => [
        MyBookingsLoaded(
          [_valetRow],
          unsentCancellations: 1,
          isSendingUnsent: true,
        ),
        MyBookingsLoaded([_valetRow]),
      ],
    );

    group('a given-up cancellation no list has shown yet', () {
      final savedAt = DateTime(2026, 12, 7, 18, 5);

      void listFails() =>
          when(() => getUpcomingBookings())
              .thenThrow(const BookingException('no answer'));

      blocTest<MyBookingsCubit, MyBookingsState>(
        'is named by the next load when the first one failed',
        setUp: () {
          sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
          listFails();
        },
        build: build,
        act: (cubit) async {
          await cubit.load();
          sendAnswers(UnsentCancellations.none);
          backendLists(_both);
          await cubit.load();
        },
        expect: () => [
          const MyBookingsLoading(),
          const MyBookingsFailure(),
          const MyBookingsLoading(),
          MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        ],
      );

      blocTest<MyBookingsCubit, MyBookingsState>(
        'is named once: the load after that one has no note',
        setUp: () {
          sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
          listFails();
        },
        build: build,
        act: (cubit) async {
          await cubit.load();
          sendAnswers(UnsentCancellations.none);
          backendLists(_both);
          await cubit.load();
          await cubit.load();
        },
        skip: 4,
        expect: () => [const MyBookingsLoading(), MyBookingsLoaded(_both)],
      );

      blocTest<MyBookingsCubit, MyBookingsState>(
        'is named by the list after "Try again" could not load one',
        build: build,
        seed: () => MyBookingsLoaded([_valetRow], unsentCancellations: 1),
        setUp: () {
          sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
          listFails();
        },
        act: (cubit) async {
          await cubit.sendUnsent();
          sendAnswers(UnsentCancellations.none);
          backendLists(_both);
          await cubit.refresh();
        },
        skip: 2,
        expect: () => [
          MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        ],
      );

      blocTest<MyBookingsCubit, MyBookingsState>(
        'is named by the next pull when the list of this one failed',
        build: build,
        seed: () => MyBookingsLoaded([_valetRow], unsentCancellations: 1),
        setUp: () {
          sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
          listFails();
        },
        act: (cubit) async {
          await cubit.refresh();
          sendAnswers(UnsentCancellations.none);
          backendLists(_both);
          await cubit.refresh();
        },
        expect: () => [
          MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        ],
      );

      blocTest<MyBookingsCubit, MyBookingsState>(
        'waits through a copy that does not list it, for a list from the '
        'backend',
        setUp: () {
          sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
          backendLists([_valetRow], savedAt: savedAt);
        },
        build: build,
        act: (cubit) async {
          await cubit.load();
          sendAnswers(UnsentCancellations.none);
          backendLists(_both);
          await cubit.refresh();
        },
        expect: () => [
          const MyBookingsLoading(),
          MyBookingsLoaded([_valetRow], savedAt: savedAt),
          MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        ],
      );

      blocTest<MyBookingsCubit, MyBookingsState>(
        'is forgotten when a list from the backend does not have it',
        setUp: () {
          sendAnswers(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
          listFails();
        },
        build: build,
        act: (cubit) async {
          await cubit.load();
          sendAnswers(UnsentCancellations.none);
          backendLists([_valetRow]);
          await cubit.load();
          backendLists(_both);
          await cubit.load();
        },
        skip: 4,
        expect: () => [const MyBookingsLoading(), MyBookingsLoaded(_both)],
      );

      blocTest<MyBookingsCubit, MyBookingsState>(
        'is named by the quiet reload after the number went down',
        build: build,
        seed: () => MyBookingsLoaded([_valetRow], unsentCancellations: 2),
        setUp: () {
          sendAnswers(const UnsentCancellations(1, gaveUp: {'bkg-1'}));
          listFails();
        },
        act: (cubit) async {
          await cubit.refresh();
          backendLists(_both);
          unsentChanges.add(1);
          await pumpEventQueue();
        },
        expect: () => [
          MyBookingsLoaded([_valetRow], unsentCancellations: 1),
          MyBookingsLoaded(
            _both,
            unsentCancellations: 1,
            notCancelled: const {'bkg-1'},
          ),
        ],
      );

      blocTest<MyBookingsCubit, MyBookingsState>(
        'is kept when a pull is dropped because the number changed under it',
        build: build,
        seed: () => MyBookingsLoaded([_valetRow], unsentCancellations: 1),
        setUp: () {
          final answer = Completer<UnsentCancellations>();
          when(() => sendUnsentCancellations(retryNow: any(named: 'retryNow')))
              .thenAnswer((_) => answer.future);
          addTearDown(() {
            if (!answer.isCompleted) answer.complete(UnsentCancellations.none);
          });
          pullAnswer = answer;
        },
        act: (cubit) async {
          final pull = cubit.refresh();
          // The outbox says so before the pull has its answer.
          unsentChanges.add(0);
          await pumpEventQueue();
          pullAnswer.complete(const UnsentCancellations(0, gaveUp: {'bkg-1'}));
          await pull;
          sendAnswers(UnsentCancellations.none);
          await cubit.refresh();
        },
        skip: 2,
        expect: () => [
          MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        ],
      );
    });

    blocTest<MyBookingsCubit, MyBookingsState>(
      'the note stays when the number of waiting cancellations changes, and '
      'leaves with a booking the quiet reload no longer lists',
      build: build,
      seed: () => MyBookingsLoaded(
        _both,
        unsentCancellations: 1,
        notCancelled: const {'bkg-1', 'bkg-2'},
      ),
      setUp: () => backendLists([_valetRow]),
      act: (cubit) async {
        unsentChanges.add(0);
        await pumpEventQueue();
      },
      expect: () => [
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1', 'bkg-2'}),
        MyBookingsLoaded([_valetRow], notCancelled: const {'bkg-2'}),
      ],
    );

    blocTest<MyBookingsCubit, MyBookingsState>(
      'cancelling the booking again takes the note away',
      build: build,
      seed: () => MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
      act: (cubit) => cubit.cancel(_wash),
      expect: () => [
        MyBookingsLoaded(_both, cancellingId: 'bkg-1'),
        MyBookingsLoaded([_valetRow]),
      ],
    );
  });

  group('the page', () {
    late _MockMyBookingsCubit cubit;

    setUp(() => cubit = _MockMyBookingsCubit());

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
              onBrowseServices: () {},
              onReschedule: (_) {},
            ),
          ),
        ),
      );
    }

    testWidgets('says that a cancellation could not be sent, above the '
        'bookings', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
      );

      final note = find.widgetWithText(ProblemNote, _one);
      expect(note, findsOneWidget);
      expect(
        tester.getBottomLeft(note).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Wash')).dy),
      );
    });

    testWidgets('counts them when there are several', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1', 'bkg-2'}),
      );

      expect(find.widgetWithText(ProblemNote, _two), findsOneWidget);
    });

    testWidgets('the booking can be cancelled and moved as before', (
      tester,
    ) async {
      await pumpPage(
        tester,
        MyBookingsLoaded([_washRow], notCancelled: const {'bkg-1'}),
      );

      final buttons = tester.widgetList<TextButton>(find.byType(TextButton));
      expect(buttons, hasLength(2));
      expect(buttons.every((button) => button.onPressed != null), isTrue);
    });

    testWidgets('stands next to the note about a cancellation that failed', (
      tester,
    ) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(
          _both,
          cancelProblem: CancelProblem.failed,
          notCancelled: const {'bkg-1'},
        ),
      );

      expect(find.byType(ProblemNote), findsNWidgets(2));
    });

    testWidgets('says it in German', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1'}),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          'Eine Stornierung konnte nicht gesendet werden. Die Buchung steht '
          'wieder in der Liste und kann erneut storniert werden.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('and for several in German', (tester) async {
      await pumpPage(
        tester,
        MyBookingsLoaded(_both, notCancelled: const {'bkg-1', 'bkg-2'}),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          '2 Stornierungen konnten nicht gesendet werden. Die Buchungen '
          'stehen wieder in der Liste und können erneut storniert werden.',
        ),
        findsOneWidget,
      );
    });
  });
}
