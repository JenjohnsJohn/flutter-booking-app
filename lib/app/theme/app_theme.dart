import 'package:material_ui/material_ui.dart';

/// Light and dark themes generated from a single seed colour.
abstract final class AppTheme {
  static const Color _seed = Color(0xFF0F766E);

  static ThemeData get light => _build(.light);

  static ThemeData get dark => _build(.dark);

  static ThemeData _build(Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: colorScheme,
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        centerTitle: false,
      ),
    );
  }
}
