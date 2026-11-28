import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Campus Navigator identity: dark navy, white and cyan, with
/// colour-coded zones like the signs on a real campus.
class AppTheme {
  static const tagline = 'Find your way, without getting lost.';

  static const primary = Color(0xFF0B2545); // dark navy
  static const accent = Color(0xFF22C1EE); // cyan
  static const accentDeep = Color(0xFF0A8DB8); // cyan for text on white
  static const paper = Color(0xFFF4F7FA);
  static const you = Color(0xFF1E6FE8); // "you are here" blue
  static const destination = Color(0xFFE0393E); // destination red
  static const ink = Color(0xFF1B2230);
  static const muted = Color(0xFF5D6676);
  static const line = Color(0xFFDDE1E6);

  /// Tests turn this off so no fonts are fetched over the network.
  static bool useGoogleFonts = true;

  static TextStyle body(TextStyle s) => useGoogleFonts ? GoogleFonts.barlow(textStyle: s) : s;

  /// Condensed display lettering, used like the type on a campus sign.
  static TextStyle display(double size,
      {Color color = ink, FontWeight weight = FontWeight.w700, double height = 1.05}) {
    final s = TextStyle(fontSize: size, color: color, fontWeight: weight, height: height);
    return useGoogleFonts ? GoogleFonts.barlowCondensed(textStyle: s) : s;
  }

  static OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w),
      );

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      secondary: accent,
      surface: Colors.white,
    ).copyWith(onSecondary: primary);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final text = useGoogleFonts
        ? base.textTheme.apply(fontFamily: GoogleFonts.barlow().fontFamily)
        : base.textTheme;

    return base.copyWith(
      scaffoldBackgroundColor: paper,
      textTheme: text.apply(bodyColor: ink, displayColor: ink),
      appBarTheme: AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: display(24, color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: _border(line),
        enabledBorder: _border(line),
        focusedBorder: _border(primary, 2),
        errorBorder: _border(const Color(0xFFC62828)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          backgroundColor: primary,
          foregroundColor: Colors.white,
          textStyle: body(const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: primary,
          side: BorderSide(color: primary.withValues(alpha: 0.3)),
          textStyle: body(const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: body(const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: primary,
        elevation: 3,
        shape: StadiumBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: accent,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStatePropertyAll(
          body(const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        side: const BorderSide(color: line),
        shape: const StadiumBorder(),
        labelStyle: body(const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
      ),
      dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: primary,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
