import 'package:booking_app/app/app.dart';
import 'package:booking_app/app/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AppConfig _config(Flavor flavor) => AppConfig(
  flavor: flavor,
  appName: 'Booking',
  apiBaseUrl: Uri.parse('https://api.example.com'),
);

void main() {
  testWidgets('shows the home screen with the configured app name', (
    tester,
  ) async {
    await tester.pumpWidget(BookingApp(config: _config(.prod)));

    expect(find.widgetWithText(AppBar, 'Booking'), findsOneWidget);
    expect(find.text('Book a service'), findsOneWidget);
  });

  testWidgets('labels non-production builds with their flavour', (
    tester,
  ) async {
    await tester.pumpWidget(BookingApp(config: _config(.staging)));

    final banner = tester.widget<Banner>(find.byType(Banner));
    expect(banner.message, 'STAGING');
  });

  testWidgets('shows no flavour banner in production', (tester) async {
    await tester.pumpWidget(BookingApp(config: _config(.prod)));

    expect(find.byType(Banner), findsNothing);
  });
}
