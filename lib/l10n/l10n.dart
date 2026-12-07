import 'package:material_ui/material_ui.dart';

import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

extension AppLocalizationsContext on BuildContext {
  /// The app's strings in the locale of this context.
  AppLocalizations get l10n => AppLocalizations.of(this);
}
