import 'package:booking_app/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps [home] in a [MaterialApp] with the app's localisation set up, so a
/// page can be pumped on its own in a chosen [locale].
Widget localizedApp({
  required Widget home,
  Locale locale = const Locale('en'),
}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
}
