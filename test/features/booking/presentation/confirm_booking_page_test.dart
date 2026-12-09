import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/presentation/cubit/confirm_booking_cubit.dart';
import 'package:booking_app/features/booking/presentation/pages/confirm_booking_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/localized_app.dart';

class _MockConfirmBookingCubit extends MockCubit<ConfirmBookingState>
    implements ConfirmBookingCubit {}

/// A Tuesday afternoon.
final _start = DateTime(2026, 12, 8, 14, 30);

void main() {
  late _MockConfirmBookingCubit cubit;
  late int doneCalls;
  late int chooseAnotherTimeCalls;

  setUp(() {
    cubit = _MockConfirmBookingCubit();
    doneCalls = 0;
    chooseAnotherTimeCalls = 0;
  });

  Future<void> pumpPage(
    WidgetTester tester,
    ConfirmBookingState state, {
    Locale locale = const Locale('en'),
  }) {
    when(() => cubit.state).thenReturn(state);
    return tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: BlocProvider<ConfirmBookingCubit>.value(
          value: cubit,
          child: ConfirmBookingPage(
            serviceId: 'svc-1',
            start: _start,
            onDone: () => doneCalls++,
            onChooseAnotherTime: () => chooseAnotherTimeCalls++,
          ),
        ),
      ),
    );
  }

  testWidgets('shows the chosen time and books it on request', (tester) async {
    when(() => cubit.confirm('svc-1', _start)).thenAnswer((_) async {});
    await pumpPage(tester, const ConfirmBookingReady());

    expect(find.widgetWithText(AppBar, 'Confirm booking'), findsOneWidget);
    expect(find.text('Tuesday, December 8, 2026'), findsOneWidget);
    expect(find.text('2:30\u202fPM'), findsOneWidget);

    await tester.tap(find.text('Book this time'));

    verify(() => cubit.confirm('svc-1', _start)).called(1);
  });

  testWidgets('replaces the button with a progress indicator while booking', (
    tester,
  ) async {
    await pumpPage(tester, const ConfirmBookingSubmitting());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('shows the booked time and leaves through Done', (tester) async {
    await pumpPage(
      tester,
      ConfirmBookingConfirmed(
        Booking(id: 'bkg-1', serviceId: 'svc-1', start: _start),
      ),
    );

    expect(find.text("You're booked."), findsOneWidget);
    expect(find.text('Tuesday, December 8, 2026'), findsOneWidget);
    expect(find.text('2:30\u202fPM'), findsOneWidget);
    expect(find.text('Book this time'), findsNothing);

    await tester.tap(find.text('Done'));

    expect(doneCalls, 1);
  });

  testWidgets('offers another time when the chosen one is gone', (
    tester,
  ) async {
    await pumpPage(tester, const ConfirmBookingSlotUnavailable());

    expect(find.text('This time is no longer available.'), findsOneWidget);
    expect(find.text('Book this time'), findsNothing);

    await tester.tap(find.text('Choose another time'));

    expect(chooseAnotherTimeCalls, 1);
    verifyNever(() => cubit.confirm(any(), any()));
  });

  testWidgets('keeps the chosen time and retries after a failure', (
    tester,
  ) async {
    when(() => cubit.confirm('svc-1', _start)).thenAnswer((_) async {});
    await pumpPage(tester, const ConfirmBookingFailure());

    expect(find.text('The booking could not be completed.'), findsOneWidget);
    expect(find.text('2:30\u202fPM'), findsOneWidget);

    await tester.tap(find.text('Try again'));

    verify(() => cubit.confirm('svc-1', _start)).called(1);
  });

  testWidgets('is translated to German', (tester) async {
    await pumpPage(
      tester,
      const ConfirmBookingReady(),
      locale: const Locale('de'),
    );

    expect(find.widgetWithText(AppBar, 'Buchung bestätigen'), findsOneWidget);
    expect(find.text('Dienstag, 8. Dezember 2026'), findsOneWidget);
    expect(find.text('14:30'), findsOneWidget);
    expect(find.text('Termin buchen'), findsOneWidget);
  });
}
