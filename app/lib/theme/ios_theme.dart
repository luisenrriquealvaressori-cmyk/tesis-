import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Sistema de Diseño inspirado en Apple iOS (iOS 17/18 Human Interface Guidelines)
class IosTheme {
  // ── Colores de Sistema Mate (Base Blanca + Azul Pizarra + Verde Salvia) ──
  static const Color systemGroupedBackground = Color(0xFFF5F7F9);
  static const Color secondarySystemGroupedBackground = Color(0xFFFFFFFF);
  static const Color tertiarySystemGroupedBackground = Color(0xFFF1F5F8);

  // Paleta mate descansada para lectura prolongada (Azul Mate + Complemento Verde Salvia Mate)
  static const Color systemGreen = Color(0xFF4E8A6E);
  static const Color primaryEmerald = Color(0xFF3C7359);
  static const Color darkEmerald = Color(0xFF294E70);
  static const Color systemBlue = Color(0xFF35628B);
  static const Color systemIndigo = Color(0xFF4A5A8A);
  static const Color systemOrange = Color(0xFFB5843A);
  static const Color systemRed = Color(0xFFB85460);
  static const Color systemTeal = Color(0xFF4E818D);

  // Colores Neutros y Estructura
  static const Color labelPrimary = Color(0xFF1E2D3B);
  static const Color labelSecondary = Color(0xFF5A6B7C);
  static const Color labelTertiary = Color(0xFF7D8E9E);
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
