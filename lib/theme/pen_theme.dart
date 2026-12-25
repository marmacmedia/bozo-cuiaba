import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Authentic "caneta azul BIC no papel sulfite" visual palette & typography.
class PenTheme {
  // Paper surfaces
  static const Color paperWhite = Color(0xFFFAF9F5);
  static const Color paperWarm = Color(0xFFF3F1E8);
  static const Color paperLine = Color(0xFFE4E7EE);

  // Classic BIC Cristal blue ballpoint ink palette
  static const Color inkBlue = Color(0xFF1546A6);
  static const Color inkBlueDark = Color(0xFF0D2F73);
  static const Color inkBlueSoft = Color(0xFF4A74C9);
  static const Color inkBlueGhost = Color(0x381546A6);
  static const Color inkBlueTint = Color(0x141546A6);

  // Semantic accents (subtle, ink-like)
  static const Color inkAlert = Color(0xFFB83227); // Red pen for warnings / undo
  static const Color inkProvisional = Color(0xFFD95B00); // Orange pen for doubles provisional score
  static const Color inkGold = Color(0xFFB57C14); // Highlight for "de boca" / General
  static const Color tableFelt = Color(0xFFEAE5D9); // Warm tabletop mat under realistic dice

  /// Handwritten style for initials, numbers in grid, and headers.
  static TextStyle handwriting({
    double size = 22,
    FontWeight weight = FontWeight.w600,
    Color color = inkBlue,
    double? height,
    double letterSpacing = 0.2,
  }) {
    try {
      return GoogleFonts.patrickHand(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );
    } catch (_) {
      return TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );
    }
  }

  /// Looser cursive/marker style for player initials above the `#` grid.
  static TextStyle initialScript({
    double size = 34,
    Color color = inkBlue,
  }) {
    try {
      return GoogleFonts.caveat(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.0,
      );
    } catch (_) {
      return TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.0,
      );
    }
  }

  static ThemeData buildTheme() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: paperWhite,
      colorScheme: ColorScheme.fromSeed(
        seedColor: inkBlue,
        surface: paperWhite,
        primary: inkBlue,
        secondary: inkBlueSoft,
        error: inkAlert,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: inkBlue,
        centerTitle: true,
      ),
    );
  }
}
