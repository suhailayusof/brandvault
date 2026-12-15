import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Remembers whether dark mode is on. Call [AppTheme.toggle] to switch.
class AppTheme {
  static final ValueNotifier<bool> darkMode = ValueNotifier<bool>(false);

  static bool get isDark => darkMode.value;

  static void toggle() => darkMode.value = !darkMode.value;
}

/// BrandVault colour palette (burgundy and cream).
/// The brand colours stay the same in both modes. The others switch between
/// a light and a dark version depending on [AppTheme.isDark].
class AppColors {
  // ---- Same in light and dark mode
  static const maroon = Color(0xFF6E0D1F); // main colour (matches the login)
  static const maroonBright = Color(0xFF9B1B33); // brighter end of gradients
  static const rose = Color(0xFFB04A5A); // softer accent
  static const brown = Color(0xFF8B5E3C); // earthy brown accent

  // Status colours
  static const amber = Color(0xFFD98E04); // draft
  static const approved = Color(0xFF2E7D32); // approved
  static const archived = Color(0xFF757575); // archived

  // ---- Switch between light and dark
  static bool get _d => AppTheme.isDark;

  /// Page background.
  static Color get cream =>
      _d ? const Color(0xFF151012) : const Color(0xFFFFFCFA);

  /// Cards, fields, sheets (white in light mode).
  static Color get surface => _d ? const Color(0xFF211A1D) : Colors.white;

  /// Soft borders and unselected chips.
  static Color get sand =>
      _d ? const Color(0xFF3A2E32) : const Color(0xFFEDE1E3);

  /// Light pink tint for chips and tiles.
  static Color get blush =>
      _d ? const Color(0xFF3B1F27) : const Color(0xFFF3DADF);
  static Color get blushLight =>
      _d ? const Color(0xFF2F1A20) : const Color(0xFFF8E6E9);

  /// Main text colour.
  static Color get ink =>
      _d ? const Color(0xFFF3E9EA) : const Color(0xFF2A1A1D);

  /// Secondary text.
  static Color get muted => _d ? const Color(0xB3FFFFFF) : Colors.black54;
  static Color get faint => _d ? const Color(0x80FFFFFF) : Colors.black45;

  /// Maroon for text, icons and borders (a lighter rose in dark mode so it
  /// stays readable).
  static Color get accent => _d ? const Color(0xFFE8A0AE) : maroon;

  static Color get danger =>
      _d ? const Color(0xFFEF6C6C) : const Color(0xFFC62828);
  static Color get errorBg =>
      _d ? const Color(0xFF3A1B1B) : const Color(0xFFFDECEA);
  static Color get errorBorder =>
      _d ? const Color(0xFF6B2C2C) : const Color(0xFFF5C6C2);
  static Color get approvedTint =>
      _d ? const Color(0xFF1F3323) : const Color(0xFFE3F1E4);

  /// Two colours of the soft page gradient.
  static Color get pageTop =>
      _d ? const Color(0xFF171113) : const Color(0xFFFFFFFF);
  static Color get pageBottom =>
      _d ? const Color(0xFF1D1317) : const Color(0xFFFCF5F6);
}

/// Shared gradients and shadows, so every page has the same polished look.
class AppStyle {
  /// Maroon button / badge gradient (same as the login button).
  static const brandGradient = LinearGradient(
    colors: [AppColors.maroon, AppColors.maroonBright],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  /// See-through (frosted glass) maroon sidebar. The first two hex digits
  /// (9E top, C7 bottom) are the opacity: lower them (e.g. 80 and A0) for more
  /// see-through, raise them (max FF) for a more solid sidebar.
  static const sidebarGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x9E4A1722), Color(0xC72B0A10)],
  );

  /// Resting shadow for cards and search bars.
  static const List<BoxShadow> softShadow = [
    BoxShadow(color: Color(0x146E0D1F), blurRadius: 20, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 1)),
  ];

  /// Shadow when a card is hovered / lifted.
  static const List<BoxShadow> liftedShadow = [
    BoxShadow(color: Color(0x266E0D1F), blurRadius: 32, offset: Offset(0, 16)),
    BoxShadow(color: Color(0x0F000000), blurRadius: 6, offset: Offset(0, 2)),
  ];

  /// Soft maroon glow under buttons.
  static const List<BoxShadow> glowShadow = [
    BoxShadow(color: Color(0x4D6E0D1F), blurRadius: 18, offset: Offset(0, 8)),
  ];
}

/// Fades a widget in and slides it up a little when it first appears.
/// [delay] (in milliseconds) lets you stagger several widgets one after another.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = 0,
    this.offset = 18,
  });

  final Widget child;
  final int delay;
  final double offset;

  @override
  Widget build(BuildContext context) {
    final total = 600 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1.0, curve: Curves.easeOutCubic),
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * offset),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

ThemeData buildAppTheme() {
  final dark = AppTheme.isDark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.maroon,
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: dark ? AppColors.accent : AppColors.maroon,
    onPrimary: dark ? const Color(0xFF3F0711) : Colors.white,
    secondary: AppColors.rose,
    onSecondary: Colors.white,
    tertiary: AppColors.brown,
    onTertiary: Colors.white,
    surface: AppColors.cream,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    outline: AppColors.sand,
    outlineVariant: AppColors.sand,
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.surface,
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surface,
    surfaceContainerHighest: AppColors.surface,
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

  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.cream,
    canvasColor: AppColors.surface,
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
      color: AppColors.surface,
      elevation: 0,
      shadowColor: const Color(0x1A6E0D1F),
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.sand),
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
      fillColor: AppColors.surface,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      hintStyle: GoogleFonts.poppins(color: AppColors.faint),
      helperStyle: GoogleFonts.poppins(fontSize: 12, color: AppColors.faint),
      prefixIconColor: const Color(0xFF8A6F75),
      suffixIconColor: const Color(0xFF8A6F75),
      floatingLabelStyle: GoogleFonts.poppins(
        color: AppColors.accent,
        fontWeight: FontWeight.w600,
      ),
      border: inputBorder(AppColors.sand),
      enabledBorder: inputBorder(AppColors.sand),
      focusedBorder: inputBorder(AppColors.accent, 1.8),
    ),

    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.maroon,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size.fromHeight(52),
        side: BorderSide(color: AppColors.accent, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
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

    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
    ),

    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: AppColors.sand,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),

    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x336E0D1F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.sand),
      ),
      textStyle: GoogleFonts.poppins(fontSize: 14, color: AppColors.ink),
    ),

    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: AppColors.accent,
    ),

    dividerTheme: DividerThemeData(color: AppColors.sand),
  );
}

/// A white rounded card with a soft shadow. Set [hoverLift] to make it rise
/// slightly (with a deeper shadow) when the mouse is over it.
class SoftCard extends StatefulWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.hoverLift = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool hoverLift;

  @override
  State<SoftCard> createState() => _SoftCardState();
}

class _SoftCardState extends State<SoftCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final lifted = widget.hoverLift && _hover;
    return MouseRegion(
      onEnter: (_) {
        if (widget.hoverLift) setState(() => _hover = true);
      },
      onExit: (_) {
        if (widget.hoverLift) setState(() => _hover = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, lifted ? -4 : 0, 0),
        padding: widget.padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: lifted ? AppColors.rose.withValues(alpha: 0.5) : AppColors.sand,
          ),
          boxShadow: lifted ? AppStyle.liftedShadow : AppStyle.softShadow,
        ),
        child: widget.child,
      ),
    );
  }
}

/// A red message box with an icon, used for form errors.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.errorBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.errorBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 20, color: error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: error, fontSize: 14, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}