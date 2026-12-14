import 'package:flutter/material.dart';

/// Core palette for the app — a monochrome, black & white "instrument cluster"
/// identity. High contrast, glanceable in sunlight / with gloves, and a clean
/// motorsport feel. All accents are grayscale so the whole UI reads black and
/// white; names are kept stable so every screen inherits the palette.
class AppColors {
  AppColors._();

  // Brand accent — pure white on dark surfaces.
  static const Color accent = Color(0xFFFFFFFF);
  static const Color accentDim = Color(0xFF9AA0A6);
  static const Color accentGlow = Color(0x22FFFFFF);

  // Secondary accent — a soft light gray.
  static const Color speed = Color(0xFFC8CDD2);

  // Semantic — mapped to grayscale to stay within black & white.
  static const Color warning = Color(0xFFB4B4B4);
  static const Color danger = Color(0xFFEDEDED);
  static const Color success = Color(0xFFD2D2D2);
  static const Color info = Color(0xFFBFBFBF);

  // Dark surfaces (default theme) — true black base.
  static const Color bg = Color(0xFF000000);
  static const Color surface = Color(0xFF121212);
  static const Color surfaceHigh = Color(0xFF1C1C1C);
  static const Color surfaceLine = Color(0xFF2C2C2C);

  // Text.
  static const Color textHigh = Color(0xFFFFFFFF);
  static const Color textMid = Color(0xFFB5B5B5);
  static const Color textLow = Color(0xFF777777);

  // Light theme surfaces.
  static const Color lightBg = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHigh = Color(0xFFF0F0F0);
  static const Color lightLine = Color(0xFFD9D9D9);
  static const Color lightTextHigh = Color(0xFF000000);
  static const Color lightTextMid = Color(0xFF4A4A4A);

  // Gauge / fuel gradient stops — white to gray.
  static const List<Color> gaugeGradient = [
    Color(0xFFFFFFFF),
    Color(0xFF8A8A8A),
  ];
  static const List<Color> dangerGradient = [
    Color(0xFF9A9A9A),
    Color(0xFFFFFFFF),
  ];
}
