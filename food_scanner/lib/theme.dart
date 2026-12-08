import 'package:flutter/material.dart';

const brandGreen = Color(0xFF1E9E4A);

/// Light and dark themes. The user picks Light, Dark or System on the Profile screen
/// (saved on the phone, see AppState.themeMode).
class AppTheme {
  static const lightBg = Color(0xFFF7F8F5);
  static const darkBg = Color(0xFF111512);
  static const darkCard = Color(0xFF1D231F);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? darkBg : lightBg;
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: ColorScheme.fromSeed(
        seedColor: brandGreen,
        brightness: b,
        primary: dark ? const Color(0xFF3DBE6A) : brandGreen,
        surface: dark ? darkBg : null,
      ),
      scaffoldBackgroundColor: bg,
      cardColor: dark ? darkCard : Colors.white,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? darkCard : Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// Colours that change with light/dark mode. Use these instead of fixed
/// Colors.black54 / Colors.white etc., so screens stay readable in dark mode.
extension AppColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Secondary text (was black54).
  Color get muted => isDark ? Colors.white70 : Colors.black54;

  /// Hint / small print (was black45).
  Color get faint => isDark ? Colors.white54 : Colors.black45;

  /// Light icons (was black38).
  Color get fainter => isDark ? Colors.white38 : Colors.black38;

  /// Empty-state icons (was black26).
  Color get faintest => isDark ? Colors.white24 : Colors.black26;

  /// Strong text (was black87).
  Color get strong => isDark ? Colors.white : Colors.black87;

  /// Card / tile background (was white).
  Color get card => isDark ? AppTheme.darkCard : Colors.white;

  /// Amber text and icons (was 0xFFB7791F).
  Color get amberText => isDark ? const Color(0xFFE8B86A) : const Color(0xFFB7791F);

  /// Orange tinted card (My Ingredient Rules on Home).
  Color get orangeTint => isDark ? const Color(0xFF3A2C14) : const Color(0xFFFFF4E0);

  /// Pale orange note background.
  Color get orangeTintSoft => isDark ? const Color(0xFF33291A) : const Color(0xFFFFF6E5);

  /// Pale green tile / selected background.
  Color get greenTint => isDark ? const Color(0xFF1C3526) : const Color(0xFFE8F5EC);

  /// Pale red chip background.
  Color get redTint => isDark ? const Color(0xFF3D211E) : const Color(0xFFFDECEA);

  /// Search-match highlight.
  Color get highlight => isDark ? const Color(0xFF6B5512) : const Color(0xFFFFE082);

  /// Placeholder box behind missing images.
  Color get placeholder => isDark ? const Color(0xFF26302A) : const Color(0xFFEFF4EC);
}
