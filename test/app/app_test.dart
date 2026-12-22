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

/// The steps the platform reports when the customer leaves the app.
void _sendToBackground(WidgetTester tester) {
  for (final AppLifecycleState state in [.inactive, .hidden, .paused]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

/// The steps the platform reports when the customer returns to the app.
void _bringBack(WidgetTester tester) {
  for (final AppLifecycleState state in [.hidden, .inactive, .resumed]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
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

  testWidgets('tells main every time the app comes back to the foreground', (
    tester,
  ) async {
    final config = _config(.prod);
    configureDependencies(config);
    var resumed = 0;
    await tester.pumpWidget(
      BookingApp(config: config, onResumed: () => resumed++),
    );
    await tester.pumpAndSettle();
    expect(resumed, 0);

    _sendToBackground(tester);
    expect(resumed, 0);
    _bringBack(tester);
    expect(resumed, 1);

    _sendToBackground(tester);
    _bringBack(tester);
    expect(resumed, 2);
  });

  testWidgets('works without anything to do on coming back', (tester) async {
    await _pumpApp(tester, .prod);

    _sendToBackground(tester);
    _bringBack(tester);

    expect(tester.takeException(), isNull);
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
