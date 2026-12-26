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

/// Two families, one job each: Amiri carries the voice (screen titles, the app
/// name, big numbers, empty-state headings) and IBM Plex Sans Arabic carries
/// everything you read or tap. Amiri is never set below 18px, where it turns
/// thin and hard to read.
class SadaText {
  const SadaText._();

  static const String family = 'IBMPlexSansArabic';
  static const String displayFamily = 'Amiri';
  static const double minDisplaySize = 18;

  static FontWeight _weight(double weight) {
    if (weight >= 700) return FontWeight.w700;
    if (weight >= 600) return FontWeight.w600;
    if (weight >= 500) return FontWeight.w500;
    return FontWeight.w400;
  }

  /// Functional text: body, list rows, buttons, labels, inputs, errors.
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
      fontWeight: _weight(weight),
      height: height,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  /// Display text in Amiri. Anything under [minDisplaySize] is raised to it so
  /// a heading never looks thin.
  static TextStyle display({
    required double size,
    double weight = 700,
    Color color = SadaColors.text,
    double height = 1.5,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: displayFamily,
      fontSize: size < minDisplaySize ? minDisplaySize : size,
      fontWeight: weight >= 700 ? FontWeight.w700 : FontWeight.w400,
      height: height,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  static TextTheme theme() {
    return TextTheme(
      displayLarge: display(size: 34, height: 1.35),
      displayMedium: display(size: 28, height: 1.35),
      headlineLarge: display(size: 24, height: 1.4),
      headlineMedium: display(size: 21, height: 1.4),
      headlineSmall: display(size: 18, height: 1.45),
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

  /// Screens arrive with a short fade and a small slide instead of the default
  /// zoom, which reads as one app rather than a stack of pages.
  static const PageTransitionsTheme pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: _SoftTransitions(),
      TargetPlatform.iOS: _SoftTransitions(),
      TargetPlatform.macOS: _SoftTransitions(),
      TargetPlatform.windows: _SoftTransitions(),
      TargetPlatform.linux: _SoftTransitions(),
      TargetPlatform.fuchsia: _SoftTransitions(),
    },
  );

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
      pageTransitionsTheme: pageTransitions,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: SadaText.display(size: 22),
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

class _SoftTransitions extends PageTransitionsBuilder {
  const _SoftTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.035),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
