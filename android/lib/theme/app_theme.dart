import 'package:flutter/material.dart';

/// BorderPass Design System aligned with `website/src/index.css`.
class AppTheme {
  // Primary Dark Shell (Sidebar / Auth / Pass Header)
  static const Color primaryDark = Color(0xFF101827);
  static const Color darkSurface = Color(0xFF172134);
  static const Color darkCard = Color(0xFF1D2A42);
  static const Color slate800 = primaryDark;
  static const Color slate100 = Color(0xFFF1F5F9);

  // Operational Light Dashboard
  static const Color bgColor = Color(0xFFF5F7FA);
  static const Color background = bgColor;
  static const Color surfaceColor = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF8FAFC);

  // Brand Accents (matches --primary-accent, --secondary-accent, --warm-accent)
  static const Color primary = Color(0xFF315EFB);
  static const Color primaryHover = Color(0xFF2448D6);
  static const Color primaryLight = Color(0xFF60A5FA);
  static const Color primarySoft = Color(0x1A315EFB);
  static const Color indigo50 = Color(0xFFEEF2FF);
  static const Color indigo700 = Color(0xFF2448D6);

  static const Color secondary = Color(0xFF0F9D91);
  static const Color secondaryLight = Color(0xFF34D399);
  static const Color emerald50 = Color(0xFFECFDF5);
  static const Color emerald600 = Color(0xFF0F9D91);

  static const Color warmAccent = Color(0xFFF3A847);

  // Typography & Borders
  static const Color textPrimary = Color(0xFF172033);
  static const Color textSecondary = Color(0xFF667085);
  static const Color textTertiary = Color(0xFF98A2B3);
  static const Color borderColor = Color(0xFFE5E9F0);
  static const Color borderStrong = Color(0xFFD0D5DD);

  // Semantic Compliance Colors
  static const Color statusGreen = Color(0xFF0F9D91);
  static const Color statusGreenBg = Color(0xFFECFDF5);
  static const Color statusYellow = Color(0xFFD97706);
  static const Color statusYellowBg = Color(0xFFFFFBEB);
  static const Color statusRed = Color(0xFFDC2626);
  static const Color statusRedBg = Color(0xFFFEF2F2);
  static const Color statusPending = Color(0xFF475569);
  static const Color statusPendingBg = Color(0xFFF1F5F9);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      primaryColor: primary,
      scaffoldBackgroundColor: bgColor,
      colorScheme: const ColorScheme.light(
        primary: primary,
        secondary: secondary,
        surface: surfaceColor,
        error: statusRed,
      ),
      textTheme: const TextTheme(
        displayLarge:
            TextStyle(color: textPrimary, fontWeight: FontWeight.w800),
        displayMedium:
            TextStyle(color: textPrimary, fontWeight: FontWeight.w800),
        bodyLarge: TextStyle(color: textPrimary),
        bodyMedium: TextStyle(color: textSecondary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 18),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: const BorderSide(color: borderStrong, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primary, width: 1.6),
        ),
        labelStyle: const TextStyle(
          color: textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        hintStyle: const TextStyle(color: textTertiary),
      ),
    );
  }
}
