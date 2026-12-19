import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// GitHub-Features-design-system tokens mapped directly from `admin_panel/DESIGN.md`.
///
/// Dark-mode-native only: near-black canvas (`#0d1117`), chroma-lifted surfaces,
/// 1px hairline borders, zero drop shadows, single cobalt primary CTA (`#1f6feb`),
/// and purple radial atmospheric glow reserved strictly for hero surfaces.
class AdminTheme {
  // --- Core Surfaces ---
  static const Color canvas = Color(0xFF0D1117);
  static const Color canvasSoft = Color(0xFF161B22);
  static const Color canvasRaised = Color(0xFF21262D);
  static const Color canvasCard = Color(0xFF0F1511);
  static const Color canvasOverlay = Color(0xFF1E2327);
  static const Color blackDeep = Color(0xFF010409);

  // --- Hairlines ---
  static const Color hairline = Color(0xFF30363D);
  static const Color hairlineStrong = Color(0xFF6E7681);

  // --- Brand & Accent ---
  static const Color primary = Color(0xFF1F6FEB); // Cobalt primary CTA
  static const Color primaryActive = Color(0xFF0A50DB); // Pressed/active cobalt
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color link = Color(0xFF58A6FF); // Inline links on dark
  static const Color linkHover = Color(0xFF79C0FF);

  // --- Purple Atmospheric & Badge Palette ---
  static const Color purpleGlowStart = Color(0xFF2D1B69);
  static const Color purpleGlowEnd = Color(0xFF0D1117);
  static const Color purpleAccent = Color(0xFF6E40C9);
  static const Color purpleIconBg = Color(0xFF3D1F8A);

  // --- Text Hierarchy ---
  static const Color ink = Color(0xFFF0F6FC);
  static const Color body = Color(0xFFD2D9D4);
  static const Color mute = Color(0xFFA4AEA6);

  // --- Semantic Status ---
  static const Color statusOnline = Color(0xFF3FB950); // success
  static const Color successMuted = Color(0xFF08872B);
  static const Color statusPending = Color(0xFFD29922); // warning
  static const Color statusVerified = Color(0xFF58A6FF); // link / info
  static const Color statusDanger = Color(0xFFF85149); // error

  // --- Secondary Button Fill ---
  static const Color secondaryBtnBg = Color(0x1FFFFFFF); // rgba(255,255,255,0.12)

  // --- Backward-Compatible Aliases ---
  static const Color bgDark = canvas;
  static const Color surfaceDark = canvasSoft;
  static const Color surfaceCard = canvasRaised;
  static const Color borderDark = hairline;
  static const Color primaryLight = link;
  static const Color accentCyan = link;
  static const Color accentPurple = purpleAccent;
  static const Color textMuted = mute;

  // --- Geometry Tokens ---
  static const double radiusButton = 6.0;
  static const double radiusCard = 8.0;
  static const double radiusLg = 12.0;

  // --- Hero Glow Gradient (Hero/Login scale ONLY) ---
  static const RadialGradient heroGlowGradient = RadialGradient(
    center: Alignment(0, -0.35),
    radius: 0.95,
    colors: [
      Color(0xA62D1B69), // subtle atmospheric violet
      Color(0x332D1B69),
      purpleGlowEnd,
    ],
    stops: [0.0, 0.45, 1.0],
  );

  // Legacy gradient alias (flat hero chroma tint — no rainbow)
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [purpleGlowStart, canvasSoft],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // --- Typography Helpers (Plus Jakarta Sans = Mona Sans VF substitute) ---
  static TextStyle sans({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color color = ink,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle mono({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w400,
    Color color = body,
    double? height,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }

  // --- Material 3 Dark Theme ---
  static ThemeData get darkTheme {
    final baseText =
        GoogleFonts.plusJakartaSansTextTheme(ThemeData.dark().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvasSoft,
      dividerColor: hairline,
      colorScheme: const ColorScheme.dark(
        primary: primary,
        onPrimary: onPrimary,
        secondary: link,
        onSecondary: canvas,
        surface: canvasSoft,
        onSurface: ink,
        error: statusDanger,
        onError: onPrimary,
        outline: hairline,
      ),
      textTheme: baseText.copyWith(
        displayLarge: sans(fontSize: 40, fontWeight: FontWeight.w600, height: 1.2),
        displayMedium: sans(fontSize: 32, fontWeight: FontWeight.w600, height: 1.25),
        headlineMedium: sans(fontSize: 24, fontWeight: FontWeight.w600, height: 1.35),
        titleLarge: sans(fontSize: 20, fontWeight: FontWeight.w600, height: 1.4),
        titleMedium: sans(fontSize: 16, fontWeight: FontWeight.w500, height: 1.5),
        bodyLarge: sans(fontSize: 16, fontWeight: FontWeight.w400, color: body, height: 1.5),
        bodyMedium: sans(fontSize: 14, fontWeight: FontWeight.w400, color: body, height: 1.43, letterSpacing: 0.21),
        bodySmall: sans(fontSize: 12, fontWeight: FontWeight.w400, color: mute, height: 1.5),
        labelLarge: sans(fontSize: 14, fontWeight: FontWeight.w400, color: ink),
        labelSmall: sans(fontSize: 12, fontWeight: FontWeight.w600, color: mute),
      ),
      cardTheme: CardThemeData(
        color: canvasCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: const BorderSide(color: hairline, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: sans(fontSize: 18, fontWeight: FontWeight.w600, color: ink),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: canvasOverlay,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: const BorderSide(color: hairline, width: 1),
        ),
        titleTextStyle: sans(fontSize: 18, fontWeight: FontWeight.w600, color: ink),
        contentTextStyle: sans(fontSize: 14, fontWeight: FontWeight.w400, color: body),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          disabledBackgroundColor: canvasRaised,
          disabledForegroundColor: mute,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: sans(fontSize: 14, fontWeight: FontWeight.w400),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
        ).copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return canvasRaised;
            if (states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.hovered)) {
              return primaryActive;
            }
            return primary;
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: secondaryBtnBg,
          foregroundColor: ink,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: const BorderSide(color: hairline, width: 1),
          textStyle: sans(fontSize: 14, fontWeight: FontWeight.w400),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: link,
          textStyle: sans(fontSize: 14, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: canvas,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: sans(fontSize: 14, color: mute),
        labelStyle: sans(fontSize: 13, color: mute),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusButton),
          borderSide: const BorderSide(color: hairline, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusButton),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusButton),
          borderSide: const BorderSide(color: statusDanger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusButton),
          borderSide: const BorderSide(color: statusDanger, width: 1.5),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusButton),
          borderSide: const BorderSide(color: hairline, width: 1),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: canvasRaised,
        contentTextStyle: sans(fontSize: 14, color: ink),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusButton),
          side: const BorderSide(color: hairline, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: hairline,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: canvasSoft,
        selectedColor: const Color(0x2E1F6FEB),
        disabledColor: canvasSoft,
        side: const BorderSide(color: hairline, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusButton),
        ),
        labelStyle: sans(fontSize: 12, fontWeight: FontWeight.w500, color: body),
        secondaryLabelStyle: sans(fontSize: 12, fontWeight: FontWeight.w500, color: link),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: canvasOverlay,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: const BorderSide(color: hairline, width: 1),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: canvasRaised,
          borderRadius: BorderRadius.circular(radiusButton),
          border: Border.all(color: hairline),
        ),
        textStyle: sans(fontSize: 12, color: ink),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: canvasRaised,
      ),
    );
  }
}
