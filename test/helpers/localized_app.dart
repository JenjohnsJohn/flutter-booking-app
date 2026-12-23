import 'package:booking_app/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps [home] in a [MaterialApp] with the app's localisation set up, so a
/// page can be pumped on its own in a chosen [locale]. Without a [theme] the
/// page gets the default one of the framework.
Widget localizedApp({
  required Widget home,
  Locale locale = const Locale('en'),
  ThemeData? theme,
}) {
  return MaterialApp(
    locale: locale,
    theme: theme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
}
