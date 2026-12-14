import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Typography. Body/labels use a clean grotesque (Inter); big numeric readouts
/// use a tabular, slightly technical face (Space Grotesk) so digits don't jump.
class AppTypography {
  AppTypography._();

  static TextTheme textTheme(Color high, Color mid) {
    final base = GoogleFonts.interTextTheme();
    return base.copyWith(
      displayLarge: GoogleFonts.spaceGrotesk(
          fontSize: 64, fontWeight: FontWeight.w700, color: high, height: 1.0),
      displayMedium: GoogleFonts.spaceGrotesk(
          fontSize: 44, fontWeight: FontWeight.w700, color: high, height: 1.0),
      headlineMedium: GoogleFonts.spaceGrotesk(
          fontSize: 28, fontWeight: FontWeight.w600, color: high),
      titleLarge: GoogleFonts.inter(
          fontSize: 20, fontWeight: FontWeight.w600, color: high),
      titleMedium: GoogleFonts.inter(
          fontSize: 16, fontWeight: FontWeight.w600, color: high),
      bodyLarge: GoogleFonts.inter(fontSize: 15, color: high, height: 1.4),
      bodyMedium: GoogleFonts.inter(fontSize: 14, color: mid, height: 1.4),
      labelLarge: GoogleFonts.inter(
          fontSize: 13, fontWeight: FontWeight.w600, color: high),
      labelMedium: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: mid,
          letterSpacing: 0.4),
      labelSmall: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.textLow,
          letterSpacing: 0.8),
    );
  }

  /// Large tabular number readout (speed, rpm, odo).
  static TextStyle readout(Color color, {double size = 48}) =>
      GoogleFonts.spaceGrotesk(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.0,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}
