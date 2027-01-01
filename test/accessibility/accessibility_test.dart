import 'package:bloc_test/bloc_test.dart';
import 'package:booking_app/app/theme/app_theme.dart';
import 'package:booking_app/features/booking/domain/entities/booking.dart';
import 'package:booking_app/features/booking/domain/entities/time_slot.dart';
import 'package:booking_app/features/booking/domain/entities/upcoming_booking.dart';
import 'package:booking_app/features/booking/presentation/cubit/available_slots_cubit.dart';
import 'package:booking_app/features/booking/presentation/cubit/confirm_booking_cubit.dart';
import 'package:booking_app/features/booking/presentation/cubit/my_bookings_cubit.dart';
import 'package:booking_app/features/booking/presentation/cubit/reschedule_booking_cubit.dart';
import 'package:booking_app/features/booking/presentation/pages/available_slots_page.dart';
import 'package:booking_app/features/booking/presentation/pages/confirm_booking_page.dart';
import 'package:booking_app/features/booking/presentation/pages/my_bookings_page.dart';
import 'package:booking_app/features/booking/presentation/pages/reschedule_booking_page.dart';
import 'package:booking_app/features/catalogue/domain/entities/service.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:booking_app/features/catalogue/presentation/cubit/service_details_cubit.dart';
import 'package:booking_app/features/catalogue/presentation/pages/catalogue_page.dart';
import 'package:booking_app/features/catalogue/presentation/pages/service_details_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/localized_app.dart';

// Every screen of the app, in the states a customer can meet, checked
// against the accessibility guidelines that flutter_test ships: tap targets
// of 48 x 48 (Android) and 44 x 44 (iOS), a label on everything that can be
// tapped, and text contrast of at least 4.5:1 (3:1 for large text). Each
// case runs in English and German, with the light and the dark theme, and
// twice more on a small phone, with the text twice and three times as
// large, where nothing may overflow. The two questions the app asks before
// it cancels or moves a booking are cases of their own: the dialog is
// opened with a tap first.
//
// What this cannot see: the order a screen reader walks through a page,
// and whether a label makes sense to somebody who hears it. The README
// says what is still open.

class _MockCatalogueCubit extends MockCubit<CatalogueState>
    implements CatalogueCubit {}

class _MockServiceDetailsCubit extends MockCubit<ServiceDetailsState>
    implements ServiceDetailsCubit {}

class _MockAvailableSlotsCubit extends MockCubit<AvailableSlotsState>
    implements AvailableSlotsCubit {}

class _MockConfirmBookingCubit extends MockCubit<ConfirmBookingState>
    implements ConfirmBookingCubit {}

class _MockMyBookingsCubit extends MockCubit<MyBookingsState>
    implements MyBookingsCubit {}

class _MockRescheduleBookingCubit extends MockCubit<RescheduleBookingState>
    implements RescheduleBookingCubit {}

const _services = [
  Service(
    id: 'svc-1',
    name: 'Wash and cut',
    duration: Duration(minutes: 45),
    priceCents: 3900,
  ),
  Service(
    id: 'svc-2',
    name: 'Colour, cut and blow-dry with a long consultation',
    duration: Duration(hours: 2, minutes: 30),
    priceCents: 14900,
  ),
];

/// A Tuesday afternoon.
final _start = DateTime(2026, 12, 8, 14, 30);
final _savedAt = DateTime(2026, 12, 7, 18, 5);
final _booking = Booking(id: 'bkg-1', serviceId: 'svc-1', start: _start);
final _upcoming = [
  UpcomingBooking(booking: _booking, serviceName: 'Wash and cut'),
  UpcomingBooking(
    booking: Booking(
      id: 'bkg-2',
      serviceId: 'svc-gone',
      start: DateTime(2026, 12, 9, 9),
    ),
  ),
];
final _slots = [
  TimeSlot(start: DateTime(2026, 12, 8, 9)),
  TimeSlot(start: DateTime(2026, 12, 8, 9, 30)),
  TimeSlot(start: DateTime(2026, 12, 9, 16)),
];

/// One screen in one state.
class _Case {
  const _Case(this.name, this.build, {this.open});

  final String name;
  final Widget Function() build;

  /// What the customer does on the screen before it is checked, for a
  /// state that only a tap brings up.
  final Future<void> Function(WidgetTester tester)? open;
}

Widget _catalogue(CatalogueState state) {
  final cubit = _MockCatalogueCubit();
  when(() => cubit.state).thenReturn(state);
  return BlocProvider<CatalogueCubit>.value(
    value: cubit,
    child: CataloguePage(
      title: 'Booking',
      onServiceSelected: (_) {},
      onShowBookings: () {},
    ),
  );
}

Widget _details(ServiceDetailsState state) {
  final cubit = _MockServiceDetailsCubit();
  when(() => cubit.state).thenReturn(state);
  return BlocProvider<ServiceDetailsCubit>.value(
    value: cubit,
    child: ServiceDetailsPage(
      serviceId: 'svc-1',
      onShowAvailableSlots: () {},
      onBackToCatalogue: () {},
    ),
  );
}

Widget _times(AvailableSlotsState state) {
  final cubit = _MockAvailableSlotsCubit();
  when(() => cubit.state).thenReturn(state);
  return BlocProvider<AvailableSlotsCubit>.value(
    value: cubit,
    child: AvailableSlotsPage(serviceId: 'svc-1', onSlotSelected: (_) {}),
  );
}

Widget _confirm(ConfirmBookingState state) {
  final cubit = _MockConfirmBookingCubit();
  when(() => cubit.state).thenReturn(state);
  return BlocProvider<ConfirmBookingCubit>.value(
    value: cubit,
    child: ConfirmBookingPage(
      serviceId: 'svc-1',
      start: _start,
      onDone: () {},
      onChooseAnotherTime: () {},
    ),
  );
}

Widget _bookings(MyBookingsState state) {
  final cubit = _MockMyBookingsCubit();
  when(() => cubit.state).thenReturn(state);
  return BlocProvider<MyBookingsCubit>.value(
    value: cubit,
    child: MyBookingsPage(onBrowseServices: () {}, onReschedule: (_) {}),
  );
}

Widget _move(RescheduleBookingState state) {
  final cubit = _MockRescheduleBookingCubit();
  when(() => cubit.state).thenReturn(state);
  return BlocProvider<RescheduleBookingCubit>.value(
    value: cubit,
    child: RescheduleBookingPage(
      bookingId: 'bkg-1',
      onDone: () {},
      onBackToBookings: () {},
    ),
  );
}

final _cases = <_Case>[
  _Case('catalogue', () => _catalogue(const CatalogueLoaded(_services))),
  _Case(
    'catalogue, saved copy',
    () => _catalogue(CatalogueLoaded(_services, savedAt: _savedAt)),
  ),
  _Case(
    'catalogue, search without a match',
    () => _catalogue(
      const CatalogueLoaded(_services, query: 'massage', matches: []),
    ),
  ),
  _Case('catalogue, failed', () => _catalogue(const CatalogueFailure())),
  _Case(
    'service details',
    () => _details(ServiceDetailsLoaded(_services[1], savedAt: _savedAt)),
  ),
  _Case(
    'service details, not found',
    () => _details(const ServiceDetailsNotFound()),
  ),
  _Case(
    'service details, failed',
    () => _details(const ServiceDetailsFailure()),
  ),
  _Case(
    'free times',
    () => _times(AvailableSlotsLoaded(_slots, savedAt: _savedAt)),
  ),
  _Case(
    'free times, saved copy while the server is busy',
    () => _times(
      AvailableSlotsLoaded(_slots, savedAt: _savedAt, backendBusy: true),
    ),
  ),
  _Case('free times, none', () => _times(const AvailableSlotsLoaded([]))),
  _Case('free times, failed', () => _times(const AvailableSlotsFailure())),
  _Case('confirm', () => _confirm(const ConfirmBookingReady())),
  _Case('confirm, booked', () => _confirm(ConfirmBookingConfirmed(_booking))),
  _Case(
    'confirm, time taken',
    () => _confirm(const ConfirmBookingSlotUnavailable()),
  ),
  _Case('confirm, failed', () => _confirm(const ConfirmBookingFailure())),
  _Case('my bookings', () => _bookings(MyBookingsLoaded(_upcoming))),
  _Case(
    'my bookings, saved copy with unsent cancellations',
    () => _bookings(
      MyBookingsLoaded(_upcoming, unsentCancellations: 2, savedAt: _savedAt),
    ),
  ),
  _Case(
    'my bookings, saved copy while the server is busy',
    () => _bookings(
      MyBookingsLoaded(_upcoming, savedAt: _savedAt, backendBusy: true),
    ),
  ),
  _Case(
    'my bookings, unsent cancellations',
    () => _bookings(MyBookingsLoaded(_upcoming, unsentCancellations: 1)),
  ),
  _Case(
    'my bookings, sending unsent cancellations',
    () => _bookings(
      MyBookingsLoaded(
        _upcoming,
        unsentCancellations: 1,
        isSendingUnsent: true,
      ),
    ),
  ),
  _Case(
    'my bookings, unsent cancellations while the server is busy',
    () => _bookings(
      MyBookingsLoaded(
        _upcoming,
        unsentCancellations: 1,
        unsentBackendBusy: true,
      ),
    ),
  ),
  _Case(
    'my bookings, both notes while the server is busy',
    () => _bookings(
      MyBookingsLoaded(
        _upcoming,
        unsentCancellations: 2,
        unsentBackendBusy: true,
        savedAt: _savedAt,
        backendBusy: true,
      ),
    ),
  ),
  _Case(
    'my bookings, too late to cancel',
    () => _bookings(
      MyBookingsLoaded(_upcoming, cancelProblem: CancelProblem.tooLate),
    ),
  ),
  _Case(
    'my bookings, cancellation failed',
    () => _bookings(
      MyBookingsLoaded(_upcoming, cancelProblem: CancelProblem.failed),
    ),
  ),
  _Case(
    'my bookings, a cancellation was given up',
    () => _bookings(MyBookingsLoaded(_upcoming, notCancelled: const {'bkg-1'})),
  ),
  _Case(
    'my bookings, cancelling one',
    () => _bookings(MyBookingsLoaded(_upcoming, cancellingId: 'bkg-1')),
  ),
  _Case(
    'my bookings, asking before a cancellation',
    () => _bookings(MyBookingsLoaded(_upcoming)),
    // The second button of the first booking; found by its place because
    // its label depends on the language.
    open: (tester) => _tapForDialog(tester, find.byType(TextButton), at: 1),
  ),
  _Case('my bookings, none', () => _bookings(const MyBookingsLoaded([]))),
  _Case('my bookings, failed', () => _bookings(const MyBookingsFailure())),
  _Case(
    'move a booking',
    () => _move(
      RescheduleBookingReady(
        upcoming: _upcoming.first,
        slots: _slots,
        slotsSavedAt: _savedAt,
      ),
    ),
  ),
  _Case(
    'move a booking, asking before the move',
    () =>
        _move(RescheduleBookingReady(upcoming: _upcoming.first, slots: _slots)),
    open: (tester) => _tapForDialog(tester, find.byIcon(Icons.schedule)),
  ),
  _Case(
    'move a booking, time taken',
    () => _move(
      RescheduleBookingReady(
        upcoming: _upcoming.first,
        slots: _slots,
        problem: RescheduleProblem.slotUnavailable,
      ),
    ),
  ),
  _Case(
    'move a booking, no free time',
    () => _move(
      RescheduleBookingReady(upcoming: _upcoming.first, slots: const []),
    ),
  ),
  _Case(
    'move a booking, not found',
    () => _move(const RescheduleBookingNotFound()),
  ),
  _Case(
    'move a booking, failed to load',
    () => _move(const RescheduleBookingLoadFailure()),
  ),
  _Case('move a booking, moved', () => _move(RescheduleBookingDone(_booking))),
];

/// Does what [c] asks for before the check.
Future<void> _open(WidgetTester tester, _Case c) async => c.open?.call(tester);

/// Taps the widget number [at] of [candidates], scrolling to it first,
/// and waits until the dialog it opens is fully there. Fails when no
/// dialog came up, so a tap that missed cannot pass as a dialog that was
/// checked.
Future<void> _tapForDialog(
  WidgetTester tester,
  Finder candidates, {
  int at = 0,
}) async {
  // In a very large font the list may not have built the row yet.
  if (candidates.evaluate().length <= at) {
    await tester.scrollUntilVisible(
      candidates,
      100,
      scrollable: find.byType(Scrollable).last,
    );
  }
  final target = candidates.at(at);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
}

void main() {
  for (final c in _cases) {
    group(c.name, () {
      for (final locale in const [Locale('en'), Locale('de')]) {
        for (final dark in const [false, true]) {
          final theme = dark ? 'dark' : 'light';
          testWidgets('meets the guidelines, $locale, $theme', (tester) async {
            final handle = tester.ensureSemantics();
            await tester.pumpWidget(
              localizedApp(
                locale: locale,
                theme: dark ? AppTheme.dark : AppTheme.light,
                home: c.build(),
              ),
            );
            await tester.pump();
            await _open(tester, c);

            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            handle.dispose();
          });
        }

        testWidgets('fits a small phone with text twice as large, $locale', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          // An overflow is reported as an error and fails the test.
          await tester.pumpWidget(
            MediaQuery.withClampedTextScaling(
              minScaleFactor: 2,
              maxScaleFactor: 2,
              child: localizedApp(locale: locale, home: c.build()),
            ),
          );
          await tester.pump();
          await _open(tester, c);

          expect(tester.takeException(), isNull);
        });

        testWidgets('fits a small phone with text three times as large, '
            '$locale', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            MediaQuery.withClampedTextScaling(
              minScaleFactor: 3,
              maxScaleFactor: 3,
              child: localizedApp(locale: locale, home: c.build()),
            ),
          );
          await tester.pump();
          await _open(tester, c);

          expect(tester.takeException(), isNull);
        });
      }
    });
  }
}
