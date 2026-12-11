import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Food Scanner look and feel (Dec 2026, toned down for a calmer, more professional
/// look). One place for colours, shapes and type, so every page looks the same:
///
/// * **Header** (every page's top bar): white with dark text and a hairline underneath
///   (near-white look, Dec 2026); dark mode keeps a dark header.
/// * **Primary** [brandGreen] (muted sage green): buttons, links, selected things.
/// * **Accent** [brandAccent] (soft ochre): used sparingly for highlights.
/// * **Slate** [brandSlate]: the My Ingredient Rules card on Home.
/// * **Background** a near-neutral off-white, **cards** white with a hairline border
///   and 16 px corners; buttons 14 px corners; bold (w800) titles.
/// * Hero cards (Home's scan card) use [brandGradient], crisp white text.
/// Dark mode uses the same roles with darker surfaces.
/// The score / risk colours (green, amber, red) are signals, not branding, and are
/// left bright on purpose.
const brandGreen = Color(0xFF2F7D5D);
const brandDeep = Color(0xFF35574C);
const brandAccent = Color(0xFFB08440);
const brandSlate = Color(0xFF4A6274);

/// Muted green-grey to soft sage: Home's scan card and other hero surfaces.
const brandGradient = LinearGradient(
  colors: [Color(0xFF2F7D5D), Color(0xFF3E9270)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Light and dark themes. The user picks Light, Dark or System on the Profile screen
/// (saved on the phone, see AppState.themeMode).
class AppTheme {
  static const lightBg = Color(0xFFF8F9F8);
  static const darkBg = Color(0xFF111413);
  static const darkCard = Color(0xFF1A221E);
  static const darkHeader = Color(0xFF18201D);
  /// Light mode top bar and Home's bottom bar (same colour, so the two bars match).
  static const barTint = Color(0xFFF0F3F1);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final card = dark ? darkCard : Colors.white;
    final header = dark ? darkHeader : barTint;   // top bar and Home's bottom bar share this colour
    final onHeader = dark ? Colors.white : const Color(0xFF1F2A26);
    final primary = dark ? const Color(0xFF6BAF8E) : brandGreen;
    final line = dark ? Colors.white12 : const Color(0xFFE4E7E5);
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
      // Pages are see-through: AppBackground (lib/widgets/food_pattern.dart) paints `bg`
      // plus the faint food pattern behind every page.
      scaffoldBackgroundColor: Colors.transparent,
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
        foregroundColor: onHeader,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // near-white header: a hairline underneath instead of a colour band
        shape: Border(bottom: BorderSide(color: line)),
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(color: onHeader, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.1),
        iconTheme: IconThemeData(color: onHeader),
        actionsIconTheme: IconThemeData(color: onHeader),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: dark ? Colors.white : primary,
        unselectedLabelColor: dark ? Colors.white70 : Colors.black54,
        indicatorColor: dark ? Colors.white : primary,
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
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        extendedSizeConstraints: const BoxConstraints.tightFor(height: 44),
        extendedTextStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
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
        actionTextColor: const Color(0xFFD9BC85),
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
  Color get line => isDark ? Colors.white12 : const Color(0xFFE4E7E5);

  /// Amber text and icons (was 0xFFB7791F).
  Color get amberText => isDark ? const Color(0xFFE8B86A) : const Color(0xFFB7791F);

  /// Orange tinted card (My Ingredient Rules on Home).
  Color get orangeTint => isDark ? const Color(0xFF2E2A22) : const Color(0xFFF7F2E8);

  /// Pale orange note background.
  Color get orangeTintSoft => isDark ? const Color(0xFF2B2720) : const Color(0xFFF9F5EE);

  /// Pale green tile / selected background.
  Color get greenTint => isDark ? const Color(0xFF1D2E27) : const Color(0xFFEAF2EE);

  /// Pale red chip background.
  Color get redTint => isDark ? const Color(0xFF3D211E) : const Color(0xFFFDECEA);

  /// Search-match highlight.
  Color get highlight => isDark ? const Color(0xFF6B5512) : const Color(0xFFFFE082);

  /// Placeholder box behind missing images.
  Color get placeholder => isDark ? const Color(0xFF242B28) : const Color(0xFFEEF1EF);
}
