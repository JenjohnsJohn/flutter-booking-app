import 'package:booking_app/app/app.dart';
import 'package:booking_app/app/config/app_config.dart';
import 'package:booking_app/app/router/app_routes.dart';
import 'package:booking_app/core/di/service_locator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AppConfig _config(Flavor flavor) => AppConfig(
  flavor: flavor,
  appName: 'Booking',
  apiBaseUrl: Uri.parse('https://api.example.com'),
);

Future<void> _pumpApp(
  WidgetTester tester,
  Flavor flavor, {
  String initialLocation = AppRoutes.catalogue,
}) async {
  final config = _config(flavor);
  configureDependencies(config);
  await tester.pumpWidget(
    BookingApp(config: config, initialLocation: initialLocation),
  );
  await tester.pumpAndSettle();
}

/// Sets the language of the simulated device for one test.
void _useDeviceLocale(WidgetTester tester, Locale locale) {
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
}

void main() {
  tearDown(sl.reset);

  testWidgets('starts on the catalogue with the configured app name', (
    tester,
  ) async {
    await _pumpApp(tester, .prod);

    expect(find.widgetWithText(AppBar, 'Booking'), findsOneWidget);
    expect(find.text('Exterior wash'), findsOneWidget);
  });

  testWidgets('searches the catalogue as the customer types', (tester) async {
    await _pumpApp(tester, .prod);

    await tester.enterText(find.byType(TextField), 'valet');
    await tester.pumpAndSettle();

    expect(find.text('Full valet'), findsOneWidget);
    expect(find.text('Exterior wash'), findsNothing);
  });

  testWidgets('labels non-production builds with their flavour', (
    tester,
  ) async {
    await _pumpApp(tester, .staging);

    final banner = tester.widget<Banner>(find.byType(Banner));
    expect(banner.message, 'STAGING');
  });

  testWidgets('shows no flavour banner in production', (tester) async {
    await _pumpApp(tester, .prod);

    expect(find.byType(Banner), findsNothing);
  });

  testWidgets('follows a German device language', (tester) async {
    _useDeviceLocale(tester, const Locale('de', 'DE'));

    await _pumpApp(tester, .prod, initialLocation: '/no-such-page');

    expect(find.widgetWithText(AppBar, 'Seite nicht gefunden'), findsOneWidget);
    expect(find.text('Leistungen ansehen'), findsOneWidget);
  });

  testWidgets('falls back to English for a language without translations', (
    tester,
  ) async {
    _useDeviceLocale(tester, const Locale('fr', 'FR'));

    await _pumpApp(tester, .prod, initialLocation: '/no-such-page');

    expect(find.widgetWithText(AppBar, 'Page not found'), findsOneWidget);
  });
}
