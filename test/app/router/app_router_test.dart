import 'package:booking_app/app/app.dart';
import 'package:booking_app/app/config/app_config.dart';
import 'package:booking_app/app/router/app_routes.dart';
import 'package:booking_app/core/di/service_locator.dart';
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
