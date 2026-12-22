import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Typography. Numbers, units and dial numerals use Exo 2 Italic, slanted like
/// the digits on the bike's meter ([figure], [readout]); everything you read
/// as text is Inter.
class AppTypography {
  AppTypography._();

  static TextTheme textTheme(Color high, Color mid) {
    // Styles not set below must still be readable on the background.
    final base = GoogleFonts.interTextTheme().apply(
      bodyColor: high,
      displayColor: high,
    );
    return base.copyWith(
      displayLarge: figure(high, size: 56),
      displayMedium: figure(high, size: 38),
      headlineMedium: figure(high, size: 26),
      titleLarge: GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: high,
      ),
      titleMedium: GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: high,
      ),
      bodyLarge: GoogleFonts.inter(fontSize: 15, color: high, height: 1.4),
      bodyMedium: GoogleFonts.inter(fontSize: 14, color: mid, height: 1.4),
      labelLarge: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: high,
      ),
      labelMedium: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: mid,
        letterSpacing: 0.4,
      ),
      bodySmall: GoogleFonts.inter(fontSize: 13, height: 1.4, color: mid),
      labelSmall: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: mid,
      ),
    );
  }

  /// Dial numerals and units, beside or around a [figure].
  static TextStyle readout(Color color, {double size = 48}) =>
      _exo(color, size, FontWeight.w600);

  /// Live numbers and totals.
  static TextStyle figure(Color color, {double size = 28}) =>
      _exo(color, size, FontWeight.w700);

  static TextStyle _exo(Color color, double size, FontWeight weight) =>
      GoogleFonts.exo2(
        fontSize: size,
        fontWeight: weight,
        fontStyle: FontStyle.italic,
        color: color,
        height: 1.0,
        // Equal-width digits, so changing values don't jitter.
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}
