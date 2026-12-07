import 'package:booking_app/app/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Flavor.parse', () {
    test('maps every known name to its flavour', () {
      for (final flavor in Flavor.values) {
        expect(Flavor.parse(flavor.name), flavor);
      }
    });

    test('rejects an unknown name instead of falling back', () {
      expect(() => Flavor.parse('production'), throwsArgumentError);
    });
  });

  group('AppConfig', () {
    test('defaults to the dev flavour when no defines are passed', () {
      final config = AppConfig.fromEnvironment();

      expect(config.flavor, Flavor.dev);
      expect(config.isProduction, isFalse);
      expect(config.apiBaseUrl.scheme, 'https');
    });

    test('only the prod flavour counts as production', () {
      AppConfig configFor(Flavor flavor) => AppConfig(
        flavor: flavor,
        appName: 'Booking',
        apiBaseUrl: Uri.parse('https://api.example.com'),
      );

      expect(configFor(.prod).isProduction, isTrue);
      expect(configFor(.staging).isProduction, isFalse);
      expect(configFor(.dev).isProduction, isFalse);
    });
  });
}
