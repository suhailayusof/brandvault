import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// BrandVault colour palette (burgundy and cream)
class AppColors {
  static const maroon = Color(0xFF6E0D1F); // main colour (matches the login)
  static const rose = Color(0xFFB04A5A); // softer accent
  static const blush = Color(0xFFF3DADF); // light tint for chips and tiles
  static const brown = Color(0xFF8B5E3C); // earthy brown accent
  static const cream = Color(0xFFFAF5EC); // page background
  static const sand = Color(0xFFEADFC8); // borders and unselected chips
  static const ink = Color(0xFF2A1A1D); // text colour

  // Status colours
  static const amber = Color(0xFFD98E04); // draft
  static const approved = Color(0xFF2E7D32); // approved
  static const archived = Color(0xFF757575); // archived
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.maroon,
    brightness: Brightness.light,
  ).copyWith(
    primary: AppColors.maroon,
    onPrimary: Colors.white,
    secondary: AppColors.rose,
    onSecondary: Colors.white,
    tertiary: AppColors.brown,
    onTertiary: Colors.white,
    surface: AppColors.cream,
    onSurface: AppColors.ink,
    error: const Color(0xFFD32F2F),
  );

  // Poppins font for every text style. It is built by hand (instead of using
  // GoogleFonts.poppinsTextTheme) so it works with every Flutter version.
  TextStyle poppins([FontWeight? weight]) =>
      GoogleFonts.poppins(color: AppColors.ink, fontWeight: weight);

  final textTheme = TextTheme(
    displayLarge: poppins(),
    displayMedium: poppins(),
    displaySmall: poppins(),
    headlineLarge: poppins(FontWeight.w700),
    headlineMedium: poppins(FontWeight.w700),
    headlineSmall: poppins(FontWeight.w700),
    titleLarge: poppins(FontWeight.w600),
    titleMedium: poppins(FontWeight.w600),
    titleSmall: poppins(FontWeight.w600),
    bodyLarge: poppins(),
    bodyMedium: poppins(),
    bodySmall: poppins(),
    labelLarge: poppins(FontWeight.w600),
    labelMedium: poppins(FontWeight.w500),
    labelSmall: poppins(FontWeight.w500),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.cream,
    textTheme: textTheme,

    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.maroon,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.poppins(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),

    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.sand),
      ),
    ),

    chipTheme: ChipThemeData(
      backgroundColor: AppColors.sand,
      selectedColor: AppColors.blush,
      labelStyle: GoogleFonts.poppins(fontSize: 13, color: AppColors.ink),
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.sand),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.sand),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.maroon, width: 2),
      ),
    ),

    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.maroon,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.maroon,
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: AppColors.maroon, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),

    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.rose,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),

    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.maroon,
      contentTextStyle: GoogleFonts.poppins(color: Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),

    dividerTheme: const DividerThemeData(color: AppColors.sand),
  );
}