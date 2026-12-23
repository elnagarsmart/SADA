import 'dart:ui' show FontVariation;

import 'package:flutter/material.dart';

/// SADA's own palette: violet accent with a cool cyan light, on a deep night
/// background. Deliberately not shared with any other app.
class SadaColors {
  const SadaColors._();

  static const Color background = Color(0xFF070B16);
  static const Color backgroundSoft = Color(0xFF0C1222);
  static const Color surface = Color(0xB3141B2E);
  static const Color surfaceSoft = Color(0x99121827);
  static const Color border = Color(0x33FFFFFF);
  static const Color edgeLight = Color(0x66C9C2FF);
  static const Color primary = Color(0xFF8C7BFF);
  static const Color accent = Color(0xFF4FD1E0);
  static const Color text = Color(0xFFF4F5FF);
  static const Color muted = Color(0xFFA6AECB);
  static const Color danger = Color(0xFFFF7089);
  static const Color success = Color(0xFF54D6A4);
}

/// Cairo is embedded so Arabic reads the same on every platform.
class SadaText {
  const SadaText._();

  static const String family = 'Cairo';

  static TextStyle style({
    required double size,
    double weight = 400,
    Color color = SadaColors.text,
    double height = 1.55,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      height: height,
      color: color,
      letterSpacing: letterSpacing,
      fontVariations: [FontVariation('wght', weight)],
    );
  }

  static TextTheme theme() {
    return TextTheme(
      displayLarge: style(size: 34, weight: 800, height: 1.3),
      displayMedium: style(size: 28, weight: 800, height: 1.3),
      headlineLarge: style(size: 24, weight: 700, height: 1.35),
      headlineMedium: style(size: 21, weight: 700, height: 1.4),
      headlineSmall: style(size: 18, weight: 700, height: 1.45),
      titleLarge: style(size: 17, weight: 700),
      titleMedium: style(size: 15, weight: 600),
      titleSmall: style(size: 13.5, weight: 600),
      bodyLarge: style(size: 15, weight: 400, height: 1.7),
      bodyMedium: style(size: 13.5, weight: 400, height: 1.65),
      bodySmall: style(size: 12, weight: 400, color: SadaColors.muted, height: 1.6),
      labelLarge: style(size: 14, weight: 700),
      labelMedium: style(size: 12.5, weight: 600, color: SadaColors.muted),
      labelSmall: style(size: 11.5, weight: 600, color: SadaColors.muted),
    );
  }
}

class SadaTheme {
  const SadaTheme._();

  static ThemeData dark() {
    final textTheme = SadaText.theme();
    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: SadaColors.background,
      fontFamily: SadaText.family,
      textTheme: textTheme,
      colorScheme: ColorScheme.fromSeed(
        seedColor: SadaColors.primary,
        brightness: Brightness.dark,
        surface: SadaColors.backgroundSoft,
      ),
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: const IconThemeData(color: SadaColors.text),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0x33101828),
        labelStyle: SadaText.style(size: 13.5, color: SadaColors.muted),
        helperStyle: SadaText.style(size: 11.5, color: SadaColors.muted),
        hintStyle: SadaText.style(size: 14, color: SadaColors.muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: _border(SadaColors.border),
        enabledBorder: _border(SadaColors.border),
        focusedBorder: _border(SadaColors.edgeLight, width: 1.4),
        errorBorder: _border(SadaColors.danger),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SadaColors.primary,
          foregroundColor: const Color(0xFF0A0E1A),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          textStyle: SadaText.style(size: 15, weight: 700, color: const Color(0xFF0A0E1A)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: SadaColors.accent,
          textStyle: SadaText.style(size: 13.5, weight: 600, color: SadaColors.accent),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: SadaColors.backgroundSoft,
        contentTextStyle: SadaText.style(size: 13, color: SadaColors.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: const DividerThemeData(color: SadaColors.border, thickness: 1),
    );
  }

  static OutlineInputBorder _border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static const BoxDecoration gradient = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: [Color(0xFF10162B), Color(0xFF080C18), Color(0xFF05070F)],
    ),
  );
}
