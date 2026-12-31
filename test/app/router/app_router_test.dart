import 'package:booking_app/app/app.dart';
import 'package:booking_app/app/config/app_config.dart';
import 'package:booking_app/app/router/app_routes.dart';
import 'package:booking_app/core/di/service_locator.dart';
import 'package:booking_app/features/booking/domain/usecases/book_slot.dart';
import 'package:booking_app/features/booking/domain/usecases/get_available_slots.dart';
import 'package:booking_app/features/booking/domain/usecases/reschedule_booking.dart';
import 'package:booking_app/features/booking/presentation/widgets/slot_list.dart';
import 'package:booking_app/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _config = AppConfig(
  flavor: .prod,
  appName: 'Booking',
  apiBaseUrl: Uri.parse('https://api.example.com'),
);

Future<void> _pumpApp(
  WidgetTester tester, {
  String initialLocation = AppRoutes.catalogue,
}) async {
  configureDependencies(_config);
  await tester.pumpWidget(
    BookingApp(config: _config, initialLocation: initialLocation),
  );
  await tester.pumpAndSettle();
}

/// Day heading and start time of the first free time in the list. Together
/// they identify the slot, so the test does not need to know the schedule.
String _firstTimeOnScreen(WidgetTester tester) {
  final texts = tester.widgetList<Text>(
    find.descendant(of: find.byType(SlotList), matching: find.byType(Text)),
  );
  return texts.take(2).map((text) => text.data).join(' ');
}

void main() {
  tearDown(sl.reset);

  testWidgets('opens the details of a service tapped in the catalogue', (
    tester,
  ) async {
    await _pumpApp(tester);

    await tester.tap(find.text('Full valet'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Full valet'), findsOneWidget);
    expect(find.text('120 min'), findsOneWidget);
  });

  testWidgets('returns to the catalogue with the back button', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('Full valet'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Booking'), findsOneWidget);
  });

  testWidgets('opens service details directly from a link', (tester) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.serviceDetails('svc-interior'),
    );

    expect(find.widgetWithText(AppBar, 'Interior clean'), findsOneWidget);
  });

  testWidgets('opens the free times of a service from its details', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.serviceDetails('svc-interior'),
    );

    await tester.tap(find.text('See available times'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Available times'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsWidgets);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Interior clean'), findsOneWidget);
  });

  testWidgets('opens the free times of a service directly from a link', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.availableSlots('svc-interior'),
    );

    expect(find.widgetWithText(AppBar, 'Available times'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsWidgets);
  });

  testWidgets('books a time from the list and returns to the catalogue', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.availableSlots('svc-interior'),
    );

    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Confirm booking'), findsOneWidget);

    await tester.tap(find.text('Book this time'));
    await tester.pumpAndSettle();
    expect(find.text("You're booked."), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Booking'), findsOneWidget);
  });

  testWidgets('a booked time is gone from the list on the way back', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.availableSlots('svc-interior'),
    );
    final firstTime = _firstTimeOnScreen(tester);

    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Book this time'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Available times'), findsOneWidget);
    expect(_firstTimeOnScreen(tester), isNot(firstTime));
  });

  testWidgets('a booked time shows up under my bookings and can be cancelled', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.availableSlots('svc-interior'),
    );
    // The last time in the list is days ahead, so it can still be cancelled.
    await tester.drag(find.byType(SlotList), const Offset(0, -5000));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Book this time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('My bookings'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'My bookings'), findsOneWidget);
    expect(find.text('Interior clean'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel booking'));
    await tester.pumpAndSettle();

    expect(find.text('You have no upcoming bookings.'), findsOneWidget);
  });

  testWidgets('moves a booking to another time from my bookings', (
    tester,
  ) async {
    await _pumpApp(tester, initialLocation: AppRoutes.bookings);
    final slots = sl<GetAvailableSlots>();
    final free = await tester.runAsync(() => slots('svc-interior'));
    // The last free time is days ahead, so the booking can still be moved
    // whatever the time of day the test runs at.
    final booked = await tester.runAsync(
      () => sl<BookSlot>()('svc-interior', free!.slots.last.start),
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
    String when(DateTime start) => l10n.bookingWhen(start, start);

    // Leaving and coming back loads the list again.
    await tester.tap(find.text('Browse services'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('My bookings'));
    await tester.pumpAndSettle();
    expect(find.text(when(booked!.start)), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Move'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Move booking'), findsOneWidget);
    expect(find.text('Interior clean'), findsOneWidget);
    expect(find.text('Current time: ${when(booked.start)}'), findsOneWidget);

    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Move the booking to this time?'), findsOneWidget);
    final newTime = tester
        .widget<Text>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining(', '),
          ),
        )
        .data!;
    expect(newTime, isNot(when(booked.start)));
    await tester.tap(find.widgetWithText(FilledButton, 'Move booking'));
    await tester.pumpAndSettle();
    expect(find.text('Your booking was moved.'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'My bookings'), findsOneWidget);
    expect(find.text(newTime), findsOneWidget);
    expect(find.text(when(booked.start)), findsNothing);
  });

  testWidgets('"Move" on a row whose time is out of date opens the booking as '
      'it is now', (tester) async {
    await _pumpApp(tester, initialLocation: AppRoutes.bookings);
    final free = await tester.runAsync(
      () => sl<GetAvailableSlots>()('svc-interior'),
    );
    // The last two free times are days ahead, so the booking can still be
    // moved whatever the time of day the test runs at.
    final starts = [for (final slot in free!.slots) slot.start];
    final first = starts[starts.length - 2];
    final second = starts.last;
    final booked = await tester.runAsync(
      () => sl<BookSlot>()('svc-interior', first),
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
    String when(DateTime start) => l10n.bookingWhen(start, start);
    await tester.tap(find.text('Browse services'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('My bookings'));
    await tester.pumpAndSettle();
    expect(find.text(when(first)), findsOneWidget);

    // Moved somewhere else while the list is on screen: the row keeps the
    // old time until the list is loaded again.
    await tester.runAsync(() => sl<RescheduleBooking>()(booked!, second));
    await tester.pump();
    expect(find.text(when(first)), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Move'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Move booking'), findsOneWidget);
    expect(find.text('Current time: ${when(second)}'), findsOneWidget);
    expect(find.text('Current time: ${when(first)}'), findsNothing);
  });

  testWidgets('a reschedule link to a booking that is gone leads to my '
      'bookings', (tester) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.rescheduleBooking('bkg-gone'),
    );
    expect(find.text('This booking can no longer be changed.'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'My bookings'));
    await tester.pumpAndSettle();

    expect(find.text('You have no upcoming bookings.'), findsOneWidget);
  });

  testWidgets('opens my bookings directly from a link', (tester) async {
    await _pumpApp(tester, initialLocation: AppRoutes.bookings);
    expect(find.text('You have no upcoming bookings.'), findsOneWidget);

    await tester.tap(find.text('Browse services'));
    await tester.pumpAndSettle();

    expect(find.text('Exterior wash'), findsOneWidget);
  });

  testWidgets('a time that cannot be booked leads back to the list', (
    tester,
  ) async {
    // A well-formed link to a time in the past, as from an old message.
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.confirmBooking(
        'svc-interior',
        DateTime(2020, 1, 6, 10),
      ),
    );

    await tester.tap(find.text('Book this time'));
    await tester.pumpAndSettle();
    expect(find.text('This time is no longer available.'), findsOneWidget);

    await tester.tap(find.text('Choose another time'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Available times'), findsOneWidget);
  });

  testWidgets('a confirm link without a start time opens the list of times', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      initialLocation: '${AppRoutes.availableSlots('svc-interior')}/confirm',
    );

    expect(find.widgetWithText(AppBar, 'Available times'), findsOneWidget);
  });

  testWidgets('a link to a service that is gone leads back to the catalogue', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      initialLocation: AppRoutes.serviceDetails('svc-wax-legacy'),
    );
    expect(find.text('This service is no longer available.'), findsOneWidget);

    await tester.tap(find.text('Browse services'));
    await tester.pumpAndSettle();

    expect(find.text('Exterior wash'), findsOneWidget);
  });

  testWidgets('an unknown location leads back to the catalogue', (
    tester,
  ) async {
    await _pumpApp(tester, initialLocation: '/no-such-page');
    expect(find.text('This page does not exist.'), findsOneWidget);

    await tester.tap(find.text('Browse services'));
    await tester.pumpAndSettle();

    expect(find.text('Exterior wash'), findsOneWidget);
  });
}
