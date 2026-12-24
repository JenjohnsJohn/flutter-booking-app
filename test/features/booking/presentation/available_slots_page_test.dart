import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/presentation/cubit/available_slots_cubit.dart';
import 'package:booking_app/features/booking/presentation/pages/available_slots_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockAvailableSlotsCubit extends MockCubit<AvailableSlotsState>
    implements AvailableSlotsCubit {}

/// Two times on a Tuesday and one on the Wednesday after.
final _loaded = AvailableSlotsLoaded([
  TimeSlot(start: DateTime(2026, 12, 8, 9)),
  TimeSlot(start: DateTime(2026, 12, 8, 14, 30)),
  TimeSlot(start: DateTime(2026, 12, 9, 9)),
]);

void main() {
  late _MockAvailableSlotsCubit cubit;
  late List<TimeSlot> selected;

  setUp(() {
    cubit = _MockAvailableSlotsCubit();
    selected = [];
  });

  Future<void> pumpPage(
    WidgetTester tester,
    AvailableSlotsState state, {
    Locale locale = const Locale('en'),
  }) {
    when(() => cubit.state).thenReturn(state);
    return tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: BlocProvider<AvailableSlotsCubit>.value(
          value: cubit,
          child: AvailableSlotsPage(
            serviceId: 'svc-1',
            onSlotSelected: selected.add,
          ),
        ),
      ),
    );
  }

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpPage(tester, const AvailableSlotsLoading());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('lists the times under one heading per day', (tester) async {
    await pumpPage(tester, _loaded);

    expect(find.widgetWithText(AppBar, 'Available times'), findsOneWidget);
    expect(find.text('Tuesday, December 8, 2026'), findsOneWidget);
    expect(find.text('Wednesday, December 9, 2026'), findsOneWidget);
    expect(find.text('9:00 AM'), findsNWidgets(2));
    expect(find.text('2:30 PM'), findsOneWidget);
  });

  testWidgets('reports the time the customer taps', (tester) async {
    await pumpPage(tester, _loaded);

    await tester.tap(find.text('2:30\u202fPM'));

    expect(selected, [TimeSlot(start: DateTime(2026, 12, 8, 14, 30))]);
  });

  testWidgets('uses German dates and the 24-hour clock in German', (
    tester,
  ) async {
    await pumpPage(tester, _loaded, locale: const Locale('de'));

    expect(find.widgetWithText(AppBar, 'Freie Termine'), findsOneWidget);
    expect(find.text('Dienstag, 8. Dezember 2026'), findsOneWidget);
    expect(find.text('09:00'), findsNWidgets(2));
    expect(find.text('14:30'), findsOneWidget);
  });

  testWidgets('says so when nothing is free', (tester) async {
    await pumpPage(tester, const AvailableSlotsLoaded([]));

    expect(find.text('No free times in the next 7 days.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  group('without a connection', () {
    // A Monday evening.
    final savedAt = DateTime(2026, 12, 7, 18, 5);
    final saved = AvailableSlotsLoaded(_loaded.slots, savedAt: savedAt);

    testWidgets('says from when the times are, above the list', (tester) async {
      await pumpPage(tester, saved);

      expect(
        find.text(
          'No connection. These times were free on Mon, Dec 7, '
          '6:05\u202fPM; some may be taken by now.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
      expect(find.text('2:30\u202fPM'), findsOneWidget);
    });

    testWidgets('says so in German', (tester) async {
      await pumpPage(tester, saved, locale: const Locale('de'));

      expect(
        find.text(
          'Keine Verbindung. Diese Termine waren am Mo., 7. Dez. um 18:05 Uhr '
          'frei; einige können inzwischen vergeben sein.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a busy server is not called a missing connection', (
      tester,
    ) async {
      when(() => cubit.load('svc-1')).thenAnswer((_) async {});
      await pumpPage(
        tester,
        AvailableSlotsLoaded(
          _loaded.slots,
          savedAt: savedAt,
          backendBusy: true,
        ),
      );

      expect(
        find.text(
          'The server is busy right now. These times were free on '
          'Mon, Dec 7, 6:05\u202fPM; some may be taken by now.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('No connection'), findsNothing);
      expect(find.text('2:30\u202fPM'), findsOneWidget);

      // Same button; whether a request goes out is for the repository.
      await tester.tap(find.widgetWithText(TextButton, 'Try again'));
      verify(() => cubit.load('svc-1')).called(1);
    });

    testWidgets('says that in German as well', (tester) async {
      await pumpPage(
        tester,
        AvailableSlotsLoaded(
          _loaded.slots,
          savedAt: savedAt,
          backendBusy: true,
        ),
        locale: const Locale('de'),
      );

      expect(
        find.text(
          'Der Server ist gerade ausgelastet. Diese Termine waren am '
          'Mo., 7. Dez. um 18:05 Uhr frei; einige können inzwischen '
          'vergeben sein.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Keine Verbindung'), findsNothing);
    });

    testWidgets('a time can still be picked', (tester) async {
      await pumpPage(tester, saved);

      await tester.tap(find.text('2:30\u202fPM'));

      expect(selected, [TimeSlot(start: DateTime(2026, 12, 8, 14, 30))]);
    });

    testWidgets('loads the same service again on "Try again"', (tester) async {
      when(() => cubit.load('svc-1')).thenAnswer((_) async {});
      await pumpPage(tester, saved);

      await tester.tap(find.widgetWithText(TextButton, 'Try again'));

      verify(() => cubit.load('svc-1')).called(1);
    });

    testWidgets('keeps the note when none of the kept times is left', (
      tester,
    ) async {
      await pumpPage(tester, AvailableSlotsLoaded(const [], savedAt: savedAt));

      expect(find.textContaining('No connection.'), findsOneWidget);
      expect(find.text('No free times in the next 7 days.'), findsOneWidget);
    });
  });

  testWidgets('shows no note when the times are fresh', (tester) async {
    await pumpPage(tester, _loaded);

    expect(find.byIcon(Icons.cloud_off), findsNothing);
  });

  testWidgets('retries the same service after a failure', (tester) async {
    when(() => cubit.load('svc-1')).thenAnswer((_) async {});
    await pumpPage(tester, const AvailableSlotsFailure());

    expect(
      find.text('The available times could not be loaded.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Try again'));

    verify(() => cubit.load('svc-1')).called(1);
  });
}
