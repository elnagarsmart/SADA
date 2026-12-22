import 'package:flutter/material.dart';

class SadaColors {
  const SadaColors._();

  static const Color background = Color(0xFF080D1C);
  static const Color surface = Color(0xCC171D37);
  static const Color surfaceSoft = Color(0xCC151B31);
  static const Color border = Color(0x334E78C9);
  static const Color primary = Color(0xFF9E8BFF);
  static const Color accent = Color(0xFF4BBCEB);
  static const Color muted = Color(0xFFAEB5D0);
  static const Color danger = Color(0xFFFF6B83);
}

class SadaTheme {
  const SadaTheme._();

  static ThemeData dark() {
    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: SadaColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: SadaColors.primary,
        brightness: Brightness.dark,
      ),
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0x33171D37),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: SadaColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: SadaColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: SadaColors.accent),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }

  static const BoxDecoration gradient = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: [Color(0xFF171C3A), Color(0xFF090D1B), Color(0xFF050811)],
    ),
  );
}
