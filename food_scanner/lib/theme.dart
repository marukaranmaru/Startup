import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Food Scanner look and feel (Dec 2026). One place for colours, shapes and type,
/// so every page looks the same:
///
/// * **Header** (every page's top bar): deep forest green [brandDeep] with white
///   text, so "Food Scanner" and page titles sit on their own colour band.
/// * **Primary** [brandGreen]: buttons, links, selected things, the score's good end.
/// * **Accent** [brandAccent] (warm orange): used sparingly for highlights.
/// * **Background** a soft green-grey, **cards** white with a hairline border and
///   16 px corners; buttons 14 px corners; bold (w800) titles.
/// * Hero cards (Home's scan card) use [brandGradient], crisp white text.
/// Dark mode uses the same roles with darker surfaces.
const brandGreen = Color(0xFF1E9E4A);
const brandDeep = Color(0xFF0B3D2E);
const brandAccent = Color(0xFFF59E0B);

/// Deep forest to fresh green: Home's scan card and other hero surfaces.
const brandGradient = LinearGradient(
  colors: [Color(0xFF0B5D3F), Color(0xFF1E9E4A)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Light and dark themes. The user picks Light, Dark or System on the Profile screen
/// (saved on the phone, see AppState.themeMode).
class AppTheme {
  static const lightBg = Color(0xFFF3F6F4);
  static const darkBg = Color(0xFF0F1412);
  static const darkCard = Color(0xFF1A221E);
  static const darkHeader = Color(0xFF13241C);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? darkBg : lightBg;
    final card = dark ? darkCard : Colors.white;
    final header = dark ? darkHeader : brandDeep;
    final primary = dark ? const Color(0xFF3DBE6A) : brandGreen;
    final line = dark ? Colors.white12 : const Color(0xFFE2E8E4);
    final scheme = ColorScheme.fromSeed(
      seedColor: brandGreen,
      brightness: b,
      primary: primary,
      secondary: brandAccent,
      surface: dark ? darkBg : null,
    );
    final shape14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final base = ThemeData(useMaterial3: true, brightness: b, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      cardColor: card,
      textTheme: base.textTheme.copyWith(
        headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
        titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      // Every page's top bar: the brand header colour band with white title and icons.
      // (Camera screens keep their own see-through bar.)
      appBarTheme: AppBarTheme(
        backgroundColor: header,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle:
            const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 0.1),
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white70,
        indicatorColor: brandAccent,
        dividerColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: line)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: shape14,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape14,
          side: BorderSide(color: primary.withValues(alpha: 0.6)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(textStyle: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        extendedTextStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: line),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: primary, width: 2)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF26332C) : brandDeep,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        actionTextColor: brandAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(color: line, space: 1),
      listTileTheme: ListTileThemeData(iconColor: primary),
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

  /// Hairline border around cards.
  Color get line => isDark ? Colors.white12 : const Color(0xFFE2E8E4);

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
