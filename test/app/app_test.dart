import 'package:booking_app/app/app.dart';
import 'package:booking_app/app/config/app_config.dart';
import 'package:booking_app/core/di/service_locator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AppConfig _config(Flavor flavor) => AppConfig(
  flavor: flavor,
  appName: 'Booking',
  apiBaseUrl: Uri.parse('https://api.example.com'),
);

Future<void> _pumpApp(WidgetTester tester, Flavor flavor) async {
  final config = _config(flavor);
  configureDependencies(config);
  await tester.pumpWidget(BookingApp(config: config));
  await tester.pumpAndSettle();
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
}
