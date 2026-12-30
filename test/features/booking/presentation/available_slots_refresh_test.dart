import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/slots_snapshot.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:booking_app/features/booking/domain/usecases/get_available_slots.dart';
import 'package:booking_app/features/booking/presentation/cubit/available_slots_cubit.dart';
import 'package:booking_app/features/booking/presentation/pages/available_slots_page.dart';
import 'package:booking_app/features/booking/presentation/widgets/slot_list.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockGetAvailableSlots extends Mock implements GetAvailableSlots {}

class _MockAvailableSlotsCubit extends MockCubit<AvailableSlotsState>
    implements AvailableSlotsCubit {}

// A Tuesday and the Wednesday after.
final _nine = TimeSlot(start: DateTime(2026, 12, 8, 9));
final _halfPastTwo = TimeSlot(start: DateTime(2026, 12, 8, 14, 30));
final _wednesday = TimeSlot(start: DateTime(2026, 12, 9, 9));

void main() {
  // The Monday evening before.
  final savedAt = DateTime(2026, 12, 7, 18, 5);

  group('AvailableSlotsCubit.refresh', () {
    late _MockGetAvailableSlots getAvailableSlots;
    // What the use case answers, one after the other.
    late List<Future<SlotsSnapshot> Function()> answers;

    setUp(() {
      getAvailableSlots = _MockGetAvailableSlots();
      answers = [];
      when(() => getAvailableSlots(any()))
          .thenAnswer((_) => answers.removeAt(0)());
    });

    Future<AvailableSlotsCubit> loaded(
      List<TimeSlot> slots, {
      DateTime? savedAt,
      bool backendBusy = false,
    }) async {
      answers.add(
        () async =>
            SlotsSnapshot(slots, savedAt: savedAt, backendBusy: backendBusy),
      );
      final cubit = AvailableSlotsCubit(getAvailableSlots);
      await cubit.load('svc-1');
      clearInteractions(getAvailableSlots);
      return cubit;
    }

    /// What [cubit] emits from now on.
    List<AvailableSlotsState> record(AvailableSlotsCubit cubit) {
      final states = <AvailableSlotsState>[];
      final sub = cubit.stream.listen(states.add);
      addTearDown(sub.cancel);
      return states;
    }

    test('does nothing before the times are loaded', () async {
      final cubit = AvailableSlotsCubit(getAvailableSlots);

      await cubit.refresh('svc-1');

      expect(cubit.state, const AvailableSlotsLoading());
      verifyNever(() => getAvailableSlots(any()));
    });

    test('does nothing after a load that failed', () async {
      answers.add(() async => throw const BookingException('boom'));
      final cubit = AvailableSlotsCubit(getAvailableSlots);
      await cubit.load('svc-1');
      clearInteractions(getAvailableSlots);

      await cubit.refresh('svc-1');

      expect(cubit.state, const AvailableSlotsFailure());
      verifyNever(() => getAvailableSlots(any()));
    });

    test('asks for the times of the service it is given, once', () async {
      final cubit = await loaded([_nine]);
      answers.add(() async => SlotsSnapshot([_nine]));

      await cubit.refresh('svc-7');

      verify(() => getAvailableSlots('svc-7')).called(1);
      verifyNoMoreInteractions(getAvailableSlots);
    });

    test('replaces the times without a loading state between', () async {
      final cubit = await loaded([_nine, _halfPastTwo]);
      final states = record(cubit);
      // 9:00 was taken meanwhile, Wednesday became free.
      answers.add(() async => SlotsSnapshot([_halfPastTwo, _wednesday]));

      await cubit.refresh('svc-1');
      await pumpEventQueue();

      expect(states, [
        AvailableSlotsLoaded([_halfPastTwo, _wednesday]),
      ]);
    });

    test('emits nothing when the times are the same', () async {
      final cubit = await loaded([_nine]);
      final states = record(cubit);
      answers.add(() async => SlotsSnapshot([_nine]));

      await cubit.refresh('svc-1');
      await pumpEventQueue();

      expect(states, isEmpty);
    });

    test('an empty list gets the time that became free', () async {
      final cubit = await loaded(const []);
      answers.add(() async => SlotsSnapshot([_wednesday]));

      await cubit.refresh('svc-1');

      expect(cubit.state, AvailableSlotsLoaded([_wednesday]));
    });

    test('a saved copy is replaced by what the backend says now', () async {
      final cubit = await loaded([_nine, _halfPastTwo], savedAt: savedAt);
      answers.add(() async => SlotsSnapshot([_halfPastTwo]));

      await cubit.refresh('svc-1');

      expect(cubit.state, AvailableSlotsLoaded([_halfPastTwo]));
    });

    test('times that were current become the saved copy when the '
        'connection has gone', () async {
      final cubit = await loaded([_nine]);
      answers.add(() async => SlotsSnapshot([_nine], savedAt: savedAt));

      await cubit.refresh('svc-1');

      expect(cubit.state, AvailableSlotsLoaded([_nine], savedAt: savedAt));
    });

    test('passes on that the backend is busy', () async {
      final cubit = await loaded([_nine], savedAt: savedAt);
      answers.add(
        () async => SlotsSnapshot([_nine], savedAt: savedAt, backendBusy: true),
      );

      await cubit.refresh('svc-1');

      expect(
        cubit.state,
        AvailableSlotsLoaded([_nine], savedAt: savedAt, backendBusy: true),
      );
    });

    test('keeps the times when the request fails, and completes', () async {
      final cubit = await loaded([_nine], savedAt: savedAt);
      final states = record(cubit);
      answers.add(() async => throw const BookingException('boom'));

      await expectLater(cubit.refresh('svc-1'), completes);
      await pumpEventQueue();

      expect(states, isEmpty);
      expect(cubit.state, AvailableSlotsLoaded([_nine], savedAt: savedAt));
    });

    test('an error that is not a BookingException is not swallowed', () async {
      final cubit = await loaded([_nine]);
      answers.add(() async => throw StateError('a bug'));

      await expectLater(cubit.refresh('svc-1'), throwsStateError);
    });

    test('drops its answer when the times were loaded meanwhile', () async {
      final cubit = await loaded([_nine]);
      final answer = Completer<SlotsSnapshot>();
      answers
        ..add(() => answer.future)
        ..add(() async => SlotsSnapshot([_halfPastTwo]));

      final refreshed = cubit.refresh('svc-1');
      await cubit.load('svc-1');
      answer.complete(SlotsSnapshot([_wednesday]));
      await refreshed;

      expect(cubit.state, AvailableSlotsLoaded([_halfPastTwo]));
    });

    test('drops its answer while a load is still out', () async {
      final cubit = await loaded([_nine]);
      final pulled = Completer<SlotsSnapshot>();
      final loading = Completer<SlotsSnapshot>();
      answers
        ..add(() => pulled.future)
        ..add(() => loading.future);

      final refreshed = cubit.refresh('svc-1');
      final load = cubit.load('svc-1');
      pulled.complete(SlotsSnapshot([_wednesday]));
      await refreshed;

      expect(cubit.state, const AvailableSlotsLoading());
      loading.complete(SlotsSnapshot([_halfPastTwo]));
      await load;
      expect(cubit.state, AvailableSlotsLoaded([_halfPastTwo]));
    });

    test('drops its answer when the load meanwhile failed', () async {
      final cubit = await loaded([_nine]);
      final answer = Completer<SlotsSnapshot>();
      answers
        ..add(() => answer.future)
        ..add(() async => throw const BookingException('boom'));

      final refreshed = cubit.refresh('svc-1');
      await cubit.load('svc-1');
      answer.complete(SlotsSnapshot([_wednesday]));
      await refreshed;

      expect(cubit.state, const AvailableSlotsFailure());
    });

    test('of two pulls the one that answers first wins', () async {
      final cubit = await loaded([_nine]);
      final first = Completer<SlotsSnapshot>();
      final second = Completer<SlotsSnapshot>();
      answers
        ..add(() => first.future)
        ..add(() => second.future);

      final one = cubit.refresh('svc-1');
      final two = cubit.refresh('svc-1');
      second.complete(SlotsSnapshot([_halfPastTwo]));
      await two;
      first.complete(SlotsSnapshot([_wednesday]));
      await one;

      expect(cubit.state, AvailableSlotsLoaded([_halfPastTwo]));
    });

    test('does not emit after the cubit was closed', () async {
      final cubit = await loaded([_nine]);
      final answer = Completer<SlotsSnapshot>();
      answers.add(() => answer.future);

      final refreshed = cubit.refresh('svc-1');
      await cubit.close();
      answer.complete(SlotsSnapshot([_wednesday]));

      await expectLater(refreshed, completes);
    });
  });

  group('AvailableSlotsPage', () {
    late _MockAvailableSlotsCubit cubit;
    late Completer<void> refreshed;
    late List<TimeSlot> selected;

    setUp(() {
      cubit = _MockAvailableSlotsCubit();
      selected = [];
      when(() => cubit.load(any())).thenAnswer((_) async {});
    });

    Future<void> pumpPage(WidgetTester tester, AvailableSlotsState state) {
      // Made here and not in setUp: a future completes in the zone it was
      // made in, and only the test body runs in the zone the tester pumps.
      refreshed = Completer<void>();
      when(() => cubit.refresh(any())).thenAnswer((_) => refreshed.future);
      when(() => cubit.state).thenReturn(state);
      return tester.pumpWidget(
        localizedApp(
          home: BlocProvider<AvailableSlotsCubit>.value(
            value: cubit,
            child: AvailableSlotsPage(
              serviceId: 'svc-7',
              onSlotSelected: selected.add,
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

    testWidgets('a pull on the times asks the cubit for this service and '
        'shows the indicator until it is done', (tester) async {
      await pumpPage(tester, AvailableSlotsLoaded([_nine, _wednesday]));

      await pull(tester, find.text('Tuesday, December 8, 2026'));

      verify(() => cubit.refresh('svc-7')).called(1);
      verifyNever(() => cubit.load(any()));
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      // The times stay.
      expect(find.text('Tuesday, December 8, 2026'), findsOneWidget);
      expect(find.text('Wednesday, December 9, 2026'), findsOneWidget);

      refreshed.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    });

    testWidgets('a short pull does nothing', (tester) async {
      await pumpPage(tester, AvailableSlotsLoaded([_nine]));

      await tester.drag(
        find.text('Tuesday, December 8, 2026'),
        const Offset(0, 20),
      );
      await tester.pumpAndSettle();

      verifyNever(() => cubit.refresh(any()));
    });

    testWidgets('one time that does not fill the screen can be pulled, '
        'below it too', (tester) async {
      await pumpPage(tester, AvailableSlotsLoaded([_nine]));

      final list = tester.getRect(find.byType(CustomScrollView));
      await tester.dragFrom(
        Offset(list.center.dx, list.bottom - 40),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.refresh('svc-7')).called(1);
    });

    testWidgets('"No free times" can be pulled, on the sentence and '
        'below it', (tester) async {
      await pumpPage(tester, const AvailableSlotsLoaded([]));

      await pull(tester, find.textContaining('No free times'));
      verify(() => cubit.refresh('svc-7')).called(1);
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      refreshed.complete();
      await tester.pumpAndSettle();

      final list = tester.getRect(find.byType(CustomScrollView));
      await tester.dragFrom(
        Offset(list.center.dx, list.bottom - 40),
        const Offset(0, 300),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      verify(() => cubit.refresh('svc-7')).called(1);
    });

    testWidgets('the sentence of the empty list stays where it was', (
      tester,
    ) async {
      await pumpPage(tester, const AvailableSlotsLoaded([]));
      final sentence = find.textContaining('No free times');
      final before = tester.getCenter(sentence);
      final page = tester.getRect(find.byType(CustomScrollView));

      // In the middle of the page, as before the list could be pulled.
      expect(before.dy, moreOrLessEquals(page.center.dy, epsilon: 1));

      await pull(tester, sentence);
      refreshed.complete();
      await tester.pumpAndSettle();

      expect(tester.getCenter(sentence), before);
    });

    testWidgets('a saved copy can be pulled, and "Try again" still loads', (
      tester,
    ) async {
      await pumpPage(
        tester,
        AvailableSlotsLoaded([_nine, _wednesday], savedAt: savedAt),
      );

      await pull(tester, find.text('Tuesday, December 8, 2026'));
      verify(() => cubit.refresh('svc-7')).called(1);
      verifyNever(() => cubit.load(any()));
      refreshed.complete();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Try again'));
      await tester.pump();
      verify(() => cubit.load('svc-7')).called(1);
      verifyNever(() => cubit.refresh(any()));
    });

    testWidgets('a pull that begins on the note of a saved copy counts', (
      tester,
    ) async {
      await pumpPage(tester, AvailableSlotsLoaded([_nine], savedAt: savedAt));

      // The note is part of the list.
      await pull(tester, find.textContaining('No connection'));

      verify(() => cubit.refresh('svc-7')).called(1);
    });

    testWidgets('a time can still be tapped, during a pull as well', (
      tester,
    ) async {
      await pumpPage(tester, AvailableSlotsLoaded([_nine, _halfPastTwo]));

      await pull(tester, find.text('Tuesday, December 8, 2026'));
      await tester.tap(find.text('2:30\u202fPM'));

      expect(selected, [_halfPastTwo]);
      refreshed.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('many times still scroll', (tester) async {
      final slots = [
        for (var day = 8; day < 20; day++)
          for (var hour = 9; hour < 17; hour++)
            TimeSlot(start: DateTime(2026, 12, day, hour)),
      ];
      await pumpPage(tester, AvailableSlotsLoaded(slots));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(find.text('Tuesday, December 8, 2026'), findsNothing);
      verifyNever(() => cubit.refresh(any()));
    });

    testWidgets('the page of a failed load is not pulled', (tester) async {
      await pumpPage(tester, const AvailableSlotsFailure());

      expect(find.byType(RefreshIndicator), findsNothing);
      await tester.drag(find.byType(Scaffold), const Offset(0, 300));
      await tester.pumpAndSettle();

      verifyNever(() => cubit.refresh(any()));
    });

    testWidgets('nothing to pull while loading', (tester) async {
      await pumpPage(tester, const AvailableSlotsLoading());

      expect(find.byType(RefreshIndicator), findsNothing);
    });
  });

  group('SlotList', () {
    Future<void> pumpList(
      WidgetTester tester, {
      RefreshCallback? onRefresh,
      ScrollController? controller,
    }) {
      return tester.pumpWidget(
        localizedApp(
          home: Scaffold(
            body: SlotList(
              slots: [_nine],
              onSlotSelected: (_) {},
              onRefresh: onRefresh,
              controller: controller,
            ),
          ),
        ),
      );
    }

    testWidgets('without onRefresh it has no indicator and the physics '
        'are left to the framework', (tester) async {
      // With a controller: without one the framework itself makes a
      // vertical list always scrollable, and there is nothing to see.
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpList(tester, controller: controller);

      expect(find.byType(RefreshIndicator), findsNothing);
      expect(
        tester.widget<CustomScrollView>(find.byType(CustomScrollView)).physics,
        isNull,
      );
    });

    testWidgets('with onRefresh a pull calls it once', (tester) async {
      var calls = 0;
      await pumpList(tester, onRefresh: () async => calls++);

      await tester.drag(find.text('9:00\u202fAM'), const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(calls, 1);
    });

    testWidgets('a short list with a controller of its own can be pulled '
        'as well', (tester) async {
      // With a controller the framework no longer lets a list move that
      // does not fill its space; the list has to say so itself.
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var calls = 0;
      await pumpList(
        tester,
        controller: controller,
        onRefresh: () async => calls++,
      );

      await tester.drag(find.text('9:00\u202fAM'), const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(calls, 1);
    });
  });
}
