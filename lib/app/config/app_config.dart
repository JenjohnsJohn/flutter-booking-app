/// The environment a build talks to.
enum Flavor {
  dev,
  staging,
  prod;

  /// Parses the `FLAVOR` compile-time value. Unknown values fail fast so a
  /// misconfigured build never silently points at the wrong backend.
  static Flavor parse(String value) => switch (value) {
    'dev' => .dev,
    'staging' => .staging,
    'prod' => .prod,
    _ => throw ArgumentError.value(
      value,
      'FLAVOR',
      'Expected one of: dev, staging, prod',
    ),
  };
}

/// Build-time configuration, injected with `--dart-define-from-file`.
///
/// Values come from `config/<flavor>.json`, so the same Dart code runs
/// against every environment and nothing environment-specific is hard-coded
/// in the widget tree.
class AppConfig {
  const AppConfig({
    required this.flavor,
    required this.appName,
    required this.apiBaseUrl,
  });

  /// Reads the values compiled into this build.
  ///
  /// Defaults to the dev flavour so `flutter run` works without arguments.
  factory AppConfig.fromEnvironment() => AppConfig(
    flavor: Flavor.parse(
      const String.fromEnvironment('FLAVOR', defaultValue: 'dev'),
    ),
    appName: const String.fromEnvironment(
      'APP_NAME',
      defaultValue: 'Booking (dev)',
    ),
    apiBaseUrl: Uri.parse(
      const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'https://api.dev.example.com',
      ),
    ),
  );

  final Flavor flavor;
  final String appName;
  final Uri apiBaseUrl;

  bool get isProduction => flavor == .prod;
}
