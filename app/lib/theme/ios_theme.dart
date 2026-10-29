import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Sistema de Diseño inspirado en Apple iOS (iOS 17/18 Human Interface Guidelines)
class IosTheme {
  // ── Colores de Sistema Apple iOS ──────────────────────────────────────
  static const Color systemGroupedBackground = Color(0xFFF2F2F7);
  static const Color secondarySystemGroupedBackground = Color(0xFFFFFFFF);
  static const Color tertiarySystemGroupedBackground = Color(0xFFF8F9FA);

  // Acentos iOS Ganaderos (Verde Esmeralda Apple + Zootécnico)
  // Verdes oscurecidos para contraste AA (texto blanco legible bajo el sol).
  static const Color systemGreen = Color(0xFF248A3D);
  static const Color primaryEmerald = Color(0xFF047857);
  static const Color darkEmerald = Color(0xFF065F46);
  static const Color systemBlue = Color(0xFF007AFF);
  static const Color systemIndigo = Color(0xFF5856D6);
  static const Color systemOrange = Color(0xFFFF9500);
  static const Color systemRed = Color(0xFFFF3B30);
  static const Color systemTeal = Color(0xFF30B0C7);

  // Colores Neutros y Estructura
  static const Color labelPrimary = Color(0xFF1C1C1E);
  static const Color labelSecondary = Color(0xFF636366);
  static const Color labelTertiary = Color(0xFF8E8E93);
  static const Color systemFill = Color(0x1F767680);
  static const Color separator = Color(0x493C3C43);

  // Cristal Glassmorphism
  static Color glassBackground = Colors.white.withValues(alpha: 0.78);
  static Color glassBorder = Colors.white.withValues(alpha: 0.4);
  static Color glassDarkBackground = const Color(0xFF1C1C1E).withValues(alpha: 0.75);

  // ── Sombras de Profundidad Suave iOS ──────────────────────────────────
  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 16,
          offset: const Offset(0, 4),
          spreadRadius: 0,
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.02),
          blurRadius: 4,
          offset: const Offset(0, 1),
          spreadRadius: 0,
        ),
      ];

  static List<BoxShadow> get floatingShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.08),
          blurRadius: 24,
          offset: const Offset(0, 8),
          spreadRadius: -2,
        ),
      ];

  // ── Bordes e Inset Grouped Radios ─────────────────────────────────────
  static final BorderRadius cardRadius = BorderRadius.circular(20);
  static final BorderRadius pillRadius = BorderRadius.circular(30);
  static final BorderRadius buttonRadius = BorderRadius.circular(16);
  static final Border cardBorder = Border.all(
    color: Colors.black.withValues(alpha: 0.05),
    width: 1.0,
  );

  // ── Estilos Tipográficos San Francisco / Inter ────────────────────────
  static TextStyle get largeTitle => GoogleFonts.inter(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: labelPrimary,
        letterSpacing: -0.6,
      );

  static TextStyle get title1 => GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: labelPrimary,
        letterSpacing: -0.4,
      );

  static TextStyle get title2 => GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: labelPrimary,
        letterSpacing: -0.3,
      );

  static TextStyle get title3 => GoogleFonts.inter(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: labelPrimary,
      );

  static TextStyle get body => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: labelPrimary,
      );

  static TextStyle get callout => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: labelPrimary,
      );

  static TextStyle get subheadline => GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        color: labelSecondary,
      );

  static TextStyle get footnote => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: labelSecondary,
        letterSpacing: 0.2,
      );

  static TextStyle get captionUpper => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: labelSecondary,
        letterSpacing: 0.8,
      );

  static TextStyle get headline => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: labelPrimary,
      );

  static TextStyle get caption => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: labelSecondary,
      );
}
