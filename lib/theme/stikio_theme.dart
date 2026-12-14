import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tokens et thème officiel de Stikio by CAPSLOCK.
class StikioColors {
  StikioColors._();

  // Couleurs principales
  static const Color violet = Color(0xFF6C3BFF);
  static const Color violetDark = Color(0xFF3D1DB0);

  static const Color soleil = Color(0xFFFFC933);
  static const Color soleilDark = Color(0xFFC99A00);

  static const Color encre = Color(0xFF1B1033);
  static const Color encreDouce = Color(0xFF5B4F7D);

  static const Color papier = Color(0xFFFBF8FF);
  static const Color lavande = Color(0xFFE9E2FF);
  static const Color lavandeDisabled = Color(0xFFEFEAFB);
  static const Color textDisabled = Color(0xFF7B7096);

  // Couleurs sémantiques
  static const Color succes = Color(0xFF0E7C5A);
  static const Color succesBg = Color(0xFFD7F3EA);
  static const Color erreur = Color(0xFFC62F3B);
  static const Color erreurHalo = Color(0xFFF6D3D6);

  // Boutons « WhatsApp » (vert foncé : texte blanc lisible, contraste ≥ 4.5:1)
  static const Color whatsapp = Color(0xFF008069);
  static const Color whatsappDark = Color(0xFF005C4B);

  static const Color white = Color(0xFFFFFFFF);
}

class StikioSpacing {
  StikioSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

/// Barres système en bord à bord (Android) : barre de gestes transparente, le
/// contenu passe dessous comme dans Pinterest. Sans voile de contraste : sinon
/// Samsung pose un blanc à 90 % sous la poignée, qui tranche sur le fond
/// lavande. La barre d'état reste réglée par chaque écran.
class StikioSystemBars {
  StikioSystemBars._();

  /// Poignée de gestes sombre, sur le fond clair de l'appli.
  static const SystemUiOverlayStyle app = SystemUiOverlayStyle(
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarDividerColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  /// Poignée claire, sur le violet du splash.
  static const SystemUiOverlayStyle splash = SystemUiOverlayStyle(
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarDividerColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );
}

class StikioRadius {
  StikioRadius._();

  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 28;
  static const double pill = 999;
}

class StikioTypography {
  StikioTypography._();

  static TextStyle display(BuildContext context, {Color? color}) =>
      GoogleFonts.bricolageGrotesque(
        fontSize: 40,
        height: 44 / 40,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.03 * 40,
        color: color ?? StikioColors.encre,
      );

  static TextStyle title(BuildContext context, {Color? color}) =>
      GoogleFonts.bricolageGrotesque(
        fontSize: 28,
        height: 32 / 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.03 * 28,
        color: color ?? StikioColors.encre,
      );

  static TextStyle subtitle(BuildContext context, {Color? color}) =>
      GoogleFonts.dmSans(
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w700,
        color: color ?? StikioColors.encre,
      );

  static TextStyle body(BuildContext context, {Color? color}) =>
      GoogleFonts.dmSans(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w400,
        color: color ?? StikioColors.encre,
      );

  static TextStyle bodyBold(BuildContext context, {Color? color}) =>
      GoogleFonts.dmSans(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w700,
        color: color ?? StikioColors.encre,
      );

  static TextStyle caption(BuildContext context, {Color? color}) =>
      GoogleFonts.dmSans(
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w500,
        color: color ?? StikioColors.encreDouce,
      );

  static TextStyle kicker(BuildContext context, {Color? color}) =>
      GoogleFonts.dmSans(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.14 * 13,
        color: color ?? StikioColors.violet,
      );
}

ThemeData buildStikioTheme() {
  final baseTextTheme = GoogleFonts.dmSansTextTheme().apply(
    bodyColor: StikioColors.encre,
    displayColor: StikioColors.encre,
  );

  final textTheme = baseTextTheme.copyWith(
    displayLarge: GoogleFonts.bricolageGrotesque(
      color: StikioColors.encre,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.03 * 40,
    ),
    headlineLarge: GoogleFonts.bricolageGrotesque(
      color: StikioColors.encre,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.03 * 32,
    ),
    headlineMedium: GoogleFonts.bricolageGrotesque(
      color: StikioColors.encre,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.03 * 28,
    ),
    titleLarge: GoogleFonts.bricolageGrotesque(
      color: StikioColors.encre,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.03 * 22,
    ),
    titleMedium: GoogleFonts.dmSans(
      color: StikioColors.encre,
      fontWeight: FontWeight.w700,
    ),
    titleSmall: GoogleFonts.dmSans(
      color: StikioColors.encre,
      fontWeight: FontWeight.w700,
    ),
    bodyMedium: GoogleFonts.dmSans(color: StikioColors.encre, fontSize: 16),
    bodySmall: GoogleFonts.dmSans(
      color: StikioColors.encreDouce,
      fontSize: 13,
      fontWeight: FontWeight.w500,
    ),
  );

  final colorScheme =
      ColorScheme.fromSeed(
        seedColor: StikioColors.violet,
        brightness: Brightness.light,
      ).copyWith(
        primary: StikioColors.violet,
        onPrimary: StikioColors.white,
        secondary: StikioColors.soleil,
        onSecondary: StikioColors.encre,
        surface: StikioColors.papier,
        onSurface: StikioColors.encre,
        surfaceContainerHighest: StikioColors.lavande,
        error: StikioColors.erreur,
        onError: StikioColors.white,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: StikioColors.papier,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: StikioColors.papier,
      foregroundColor: StikioColors.encre,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: GoogleFonts.bricolageGrotesque(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.03 * 22,
        color: StikioColors.encre,
      ),
    ),
    cardTheme: CardThemeData(
      color: StikioColors.lavande,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StikioRadius.lg),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: StikioColors.encre,
      contentTextStyle: GoogleFonts.dmSans(
        color: StikioColors.white,
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StikioRadius.md),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: StikioColors.papier,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StikioRadius.xl),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: StikioColors.papier,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(StikioRadius.xl),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: StikioColors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StikioRadius.md),
        borderSide: const BorderSide(color: StikioColors.violet, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StikioRadius.md),
        borderSide: const BorderSide(color: StikioColors.lavande, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StikioRadius.md),
        borderSide: const BorderSide(color: StikioColors.violet, width: 2),
      ),
    ),
  );
}
