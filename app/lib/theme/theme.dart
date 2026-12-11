import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'ios_theme.dart';

class AppTheme {
  static const Color primary = IosTheme.systemBlue;
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFE0EBF5);
  static const Color onPrimaryContainer = Color(0xFF1B3249);

  static const Color secondary = IosTheme.primaryEmerald;
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color secondaryContainer = Color(0xFFE1EFE7);
  static const Color onSecondaryContainer = Color(0xFF1F3B2E);

  static const Color tertiary = IosTheme.systemOrange;
  static const Color onTertiary = Color(0xFFFFFFFF);
  static const Color tertiaryContainer = Color(0xFFF5EDDC);
  static const Color onTertiaryContainer = Color(0xFF664621);

  static const Color error = IosTheme.systemRed;
  static const Color onError = Color(0xFFFFFFFF);
  static const Color errorContainer = Color(0xFFF7E4E6);
  static const Color onErrorContainer = Color(0xFF6E2C36);

  static const Color background = IosTheme.systemGroupedBackground;
  static const Color onBackground = IosTheme.labelPrimary;
  static const Color surface = IosTheme.secondarySystemGroupedBackground;
  static const Color onSurface = IosTheme.labelPrimary;

  static const Color surfaceVariant = Color(0xFFE5E7EB);
  static const Color onSurfaceVariant = IosTheme.labelSecondary;
  static const Color outline = Color(0xFFD1D5DB);
  static const Color outlineVariant = Color(0xFFE5E7EB);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.light(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        onPrimaryContainer: onPrimaryContainer,
        secondary: secondary,
        onSecondary: onSecondary,
        secondaryContainer: secondaryContainer,
        onSecondaryContainer: onSecondaryContainer,
        tertiary: tertiary,
        onTertiary: onTertiary,
        tertiaryContainer: tertiaryContainer,
        onTertiaryContainer: onTertiaryContainer,
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        surface: surface,
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant,
        outline: outline,
        outlineVariant: outlineVariant,
      ),
      scaffoldBackgroundColor: background,
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: IosTheme.cardRadius,
          side: BorderSide(color: Colors.black.withValues(alpha: 0.05), width: 1),
        ),
      ),
      textTheme: GoogleFonts.interTextTheme().copyWith(
        headlineLarge: IosTheme.largeTitle,
        headlineMedium: IosTheme.title1,
        titleLarge: IosTheme.title2,
        bodyLarge: IosTheme.body,
        bodyMedium: IosTheme.callout,
        labelLarge: IosTheme.subheadline,
        labelMedium: IosTheme.footnote,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: IosTheme.labelPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: IosTheme.buttonRadius),
          textStyle: IosTheme.callout.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primary, width: 2),
        ),
        labelStyle: IosTheme.footnote.copyWith(fontWeight: FontWeight.w600),
        hintStyle: IosTheme.subheadline.copyWith(color: IosTheme.labelSecondary),
      ),
    );
  }

  /// Tema de alto contraste optimizado para uso bajo luz solar directa en campo.
  static ThemeData get highContrastTheme {
    const hcPrimary = Color(0xFF065F46);
    const hcText = Color(0xFF000000);
    const hcBorder = Color(0xFF1F2937);

    return ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.light(
        primary: hcPrimary,
        onPrimary: Colors.white,
        primaryContainer: Color(0xFFA7F3D0),
        onPrimaryContainer: hcText,
        secondary: Color(0xFF14532D),
        onSecondary: Colors.white,
        secondaryContainer: Color(0xFFBBF7D0),
        onSecondaryContainer: hcText,
        tertiary: Color(0xFFB45309),
        onTertiary: Colors.white,
        tertiaryContainer: Color(0xFFFDE68A),
        onTertiaryContainer: hcText,
        error: Color(0xFFB91C1C),
        onError: Colors.white,
        errorContainer: Color(0xFFFECACA),
        onErrorContainer: hcText,
        surface: Colors.white,
        onSurface: hcText,
        onSurfaceVariant: Color(0xFF1E293B),
        outline: hcBorder,
        outlineVariant: hcBorder,
      ),
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: IosTheme.cardRadius,
          side: const BorderSide(color: hcBorder, width: 1.8),
        ),
      ),
      textTheme: GoogleFonts.interTextTheme().copyWith(
        headlineLarge: IosTheme.largeTitle.copyWith(
          color: hcText,
          fontWeight: FontWeight.w900,
        ),
        headlineMedium: IosTheme.title1.copyWith(
          color: hcText,
          fontWeight: FontWeight.w800,
        ),
        titleLarge: IosTheme.title2.copyWith(
          color: hcText,
          fontWeight: FontWeight.w800,
        ),
        bodyLarge: IosTheme.body.copyWith(
          color: hcText,
          fontSize: 17,
          fontWeight: FontWeight.w500,
        ),
        bodyMedium: IosTheme.callout.copyWith(
          color: hcText,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        labelLarge: IosTheme.subheadline.copyWith(
          color: hcText,
          fontWeight: FontWeight.w700,
        ),
        labelMedium: IosTheme.footnote.copyWith(
          color: const Color(0xFF0F172A),
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: hcText,
        elevation: 0,
        centerTitle: true,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: hcPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: IosTheme.buttonRadius,
            side: const BorderSide(color: hcText, width: 1.4),
          ),
          textStyle: IosTheme.callout.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: hcBorder, width: 1.8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: hcBorder, width: 1.8),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: hcPrimary, width: 2.5),
        ),
        labelStyle: IosTheme.footnote.copyWith(
          color: hcText,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
        hintStyle: IosTheme.subheadline.copyWith(
          color: const Color(0xFF334155),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

