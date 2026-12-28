import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SADA's identity, chosen with Marwan: warm paper, deep green and a gold
/// thread — the feel of a mushaf page rather than a generic app. One shape,
/// two palettes: a light one for the day and a warm dark one for night.
class SadaPalette {
  const SadaPalette({
    required this.background,
    required this.backgroundSoft,
    required this.surface,
    required this.surfaceSoft,
    required this.border,
    required this.edgeLight,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.text,
    required this.muted,
    required this.danger,
    required this.success,
  });

  final Color background;
  final Color backgroundSoft;
  final Color surface;
  final Color surfaceSoft;
  final Color border;
  final Color edgeLight;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color text;
  final Color muted;
  final Color danger;
  final Color success;
}

class SadaPalettes {
  const SadaPalettes._();

  /// (أ) iPhone-clean: light grey ground, white cards, one blue.
  static const SadaPalette clean = SadaPalette(
    background: Color(0xFFF2F2F7),
    backgroundSoft: Color(0xFFEDEDF2),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFF7F7FA),
    border: Color(0xFFE3E3EA),
    edgeLight: Color(0xFF0A6CFF),
    primary: Color(0xFF0A6CFF),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFF0A6CFF),
    text: Color(0xFF101014),
    muted: Color(0xFF8A8A94),
    danger: Color(0xFFD1372B),
    success: Color(0xFF2E9E63),
  );

  /// (ب) iPhone night: true black, #1C1C1E cards, the same single blue.
  static const SadaPalette night = SadaPalette(
    background: Color(0xFF000000),
    backgroundSoft: Color(0xFF0A0A0C),
    surface: Color(0xFF1C1C1E),
    surfaceSoft: Color(0xFF242427),
    border: Color(0xFF2C2C2E),
    edgeLight: Color(0xFF0A84FF),
    primary: Color(0xFF0A84FF),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFF0A84FF),
    text: Color(0xFFF5F5F7),
    muted: Color(0xFF9A9AA2),
    danger: Color(0xFFFF6B63),
    success: Color(0xFF32D583),
  );

  /// Paper: cream ground, white cards, deep green as the one strong colour and
  /// gold only as a thread (numbers, small marks, the app name).
  static const SadaPalette light = SadaPalette(
    background: Color(0xFFFAF6EC),
    backgroundSoft: Color(0xFFF2ECDD),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFFDFAF2),
    border: Color(0xFFE7DDC7),
    edgeLight: Color(0xFF0E4D3A),
    primary: Color(0xFF0E4D3A),
    onPrimary: Color(0xFFFDFBF4),
    accent: Color(0xFFB08A3E),
    text: Color(0xFF1C1A14),
    muted: Color(0xFF7B7565),
    danger: Color(0xFFA9342B),
    success: Color(0xFF2C6B52),
  );

  /// The same warmth at night: olive-black ground, deep green surfaces, gold
  /// kept for numbers and the app name. Never neon, never pure black on white.
  static const SadaPalette dark = SadaPalette(
    background: Color(0xFF14150F),
    backgroundSoft: Color(0xFF1A1C15),
    surface: Color(0xFF212419),
    surfaceSoft: Color(0xFF272B20),
    border: Color(0xFF34382A),
    edgeLight: Color(0xFFC9A45E),
    primary: Color(0xFF2C7A5E),
    onPrimary: Color(0xFFF6F3E8),
    accent: Color(0xFFD2AC63),
    text: Color(0xFFF3EFE2),
    muted: Color(0xFFA9A491),
    danger: Color(0xFFE2897C),
    success: Color(0xFF7FC9A6),
  );
}

/// Colours that belong to someone else's brand. They are the only fixed
/// colours in the app, and they live here so a screen never invents one.
class SadaBrandColors {
  const SadaBrandColors._();

  static const Color facebook = Color(0xFF1877F2);
  static const Color whatsapp = Color(0xFF25D366);
  static const Color telegram = Color(0xFF2AABEE);
  static const Color instagram = Color(0xFFE1306C);
  static const Color tiktok = Color(0xFF111111);
  static const Color appStore = Color(0xFF0A84FF);

  /// Text and icons drawn on top of a brand colour.
  static const Color onBrand = Color(0xFFFFFFFF);
}

/// The twelve gradients a person without a picture gets, by account id. They
/// are identity, not theme: the same account keeps the same colour in every
/// theme, and every one of them is picked to sit quietly next to all four
/// palettes.
class SadaAvatarPalette {
  const SadaAvatarPalette._();

  static const List<List<Color>> gradients = [
    [Color(0xFF8C7BFF), Color(0xFF4FD1E0)],
    [Color(0xFFFF8A65), Color(0xFFFFC46B)],
    [Color(0xFF54D6A4), Color(0xFF3AA6C9)],
    [Color(0xFFE96B9B), Color(0xFF9B6BFF)],
    [Color(0xFF4B7BEC), Color(0xFF8C7BFF)],
    [Color(0xFFF2A65A), Color(0xFFE9573F)],
    [Color(0xFF2BC0A0), Color(0xFF7ADFBB)],
    [Color(0xFF7F7FD5), Color(0xFF91EAE4)],
    [Color(0xFFFFB75E), Color(0xFFED8F03)],
    [Color(0xFF6A8DFF), Color(0xFF2B3A67)],
    [Color(0xFFB06AB3), Color(0xFF4568DC)],
    [Color(0xFF11998E), Color(0xFF38EF7D)],
  ];

  /// The letter on top of a gradient, and the ring around it.
  static const Color initials = Color(0xFFFFFFFF);
  static const Color ring = Color(0x22FFFFFF);
}

/// The three looks Marwan picked. Each one is a whole theme — ground, cards,
/// one accent, type, corners and spacing — not a recolour of the same screen.
enum SadaThemeId { clean, night, quran }

class SadaThemeSet {
  const SadaThemeSet({
    required this.id,
    required this.label,
    required this.hint,
    required this.palette,
    required this.amiriDisplay,
    required this.radius,
    required this.pagePadding,
    required this.cardGap,
  });

  final SadaThemeId id;
  final String label;
  final String hint;
  final SadaPalette palette;

  /// The warm reading theme sets titles in Amiri; the two iPhone looks stay
  /// entirely in IBM Plex Sans Arabic.
  final bool amiriDisplay;
  final double radius;
  final double pagePadding;
  final double cardGap;

  bool get isDark => palette == SadaPalettes.night;
}

class SadaThemes {
  const SadaThemes._();

  static const SadaThemeSet clean = SadaThemeSet(
    id: SadaThemeId.clean,
    label: 'فاتح',
    hint: 'نظيف زي الآيفون: رمادي فاتح وكروت بيضاء',
    palette: SadaPalettes.clean,
    amiriDisplay: false,
    radius: 24,
    pagePadding: 20,
    cardGap: 14,
  );

  static const SadaThemeSet night = SadaThemeSet(
    id: SadaThemeId.night,
    label: 'غامق',
    hint: 'أسود هادي للمتابعة بالليل',
    palette: SadaPalettes.night,
    amiriDisplay: false,
    radius: 24,
    pagePadding: 20,
    cardGap: 14,
  );

  static const SadaThemeSet quran = SadaThemeSet(
    id: SadaThemeId.quran,
    label: 'قرآني',
    hint: 'كريمي وأخضر غامق ولمسة ذهبي',
    palette: SadaPalettes.light,
    amiriDisplay: true,
    radius: 26,
    pagePadding: 22,
    cardGap: 16,
  );

  static const List<SadaThemeSet> all = [quran, clean, night];

  static SadaThemeSet byId(SadaThemeId id) {
    switch (id) {
      case SadaThemeId.clean:
        return clean;
      case SadaThemeId.night:
        return night;
      case SadaThemeId.quran:
        return quran;
    }
  }

  static SadaThemeSet get current => _current;
  static SadaThemeSet _current = quran;

  static void activate(SadaThemeSet set) {
    _current = set;
    SadaColors.palette = set.palette;
  }
}

/// Every screen reads its colours from here, so switching the palette switches
/// the whole app without touching a single screen.
class SadaColors {
  const SadaColors._();

  static SadaPalette _palette = SadaPalettes.light;

  static SadaPalette get palette => _palette;
  static set palette(SadaPalette value) => _palette = value;

  static Color get background => _palette.background;
  static Color get backgroundSoft => _palette.backgroundSoft;
  static Color get surface => _palette.surface;
  static Color get surfaceSoft => _palette.surfaceSoft;
  static Color get border => _palette.border;
  static Color get edgeLight => _palette.edgeLight;
  static Color get primary => _palette.primary;
  static Color get onPrimary => _palette.onPrimary;
  static Color get accent => _palette.accent;
  static Color get text => _palette.text;
  static Color get muted => _palette.muted;
  static Color get danger => _palette.danger;
  static Color get success => _palette.success;

  /// The soft shadow that lifts a card off the paper: barely there, wide, warm.
  static List<BoxShadow> get shadow => _palette == SadaPalettes.dark
      ? const [BoxShadow(color: Color(0x33000000), blurRadius: 22, offset: Offset(0, 8))]
      : const [BoxShadow(color: Color(0x14000000), blurRadius: 22, offset: Offset(0, 8))];

  /// A hairline for the rare place a card needs an edge; most cards have none.
  static Border? get hairline => _palette == SadaPalettes.dark ? null : null;
}

/// One family for everything: Tajawal. Marwan asked for a single font across
/// the whole app, so titles, body, buttons and numbers all come from it — a
/// second family is how the app started looking like two apps.
class SadaText {
  const SadaText._();

  static const String family = 'Tajawal';
  static const String displayFamily = 'Tajawal';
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
    Color? color,
    double height = 1.6,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: _weight(weight),
      height: height,
      color: color ?? SadaColors.text,
      letterSpacing: letterSpacing,
    );
  }

  /// Display text: the same family, heavier and larger. Anything under
  /// [minDisplaySize] is raised to it so a heading never looks thin.
  static TextStyle display({
    required double size,
    double weight = 700,
    Color? color,
    double height = 1.45,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: displayFamily,
      fontSize: size < minDisplaySize ? minDisplaySize : size,
      fontWeight: weight >= 700 ? FontWeight.w700 : FontWeight.w400,
      height: height,
      color: color ?? SadaColors.text,
      letterSpacing: letterSpacing,
    );
  }

  static TextTheme theme() {
    return TextTheme(
      displayLarge: display(size: 34, height: 1.3),
      displayMedium: display(size: 28, height: 1.3),
      headlineLarge: display(size: 25, height: 1.35),
      headlineMedium: display(size: 22, height: 1.35),
      headlineSmall: display(size: 19, height: 1.4),
      titleLarge: style(size: 17, weight: 700),
      titleMedium: style(size: 15, weight: 600),
      titleSmall: style(size: 13.5, weight: 600),
      bodyLarge: style(size: 15, height: 1.75),
      bodyMedium: style(size: 13.5, height: 1.7),
      bodySmall: style(size: 12, color: SadaColors.muted, height: 1.6),
      labelLarge: style(size: 14, weight: 700),
      labelMedium: style(size: 12.5, weight: 600, color: SadaColors.muted),
      labelSmall: style(size: 11.5, weight: 600, color: SadaColors.muted),
    );
  }
}

/// Light or dark, the person's choice, remembered between launches.
class SadaThemeMode {
  const SadaThemeMode._();

  static const String _key = 'sada_theme';

  /// The warm reading theme is what a new person sees first.
  static final ValueNotifier<SadaThemeId> id = ValueNotifier<SadaThemeId>(SadaThemeId.quran);

  /// A build-time override, used only for producing screenshots of each look.
  static const String _forced = String.fromEnvironment('THEME_OVERRIDE');

  static Future<void> load() async {
    if (_forced.isNotEmpty) {
      final forced = SadaThemeId.values.where((t) => t.name == _forced);
      if (forced.isNotEmpty) {
        id.value = forced.first;
        SadaThemes.activate(SadaThemes.byId(id.value));
        return;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      final found = SadaThemeId.values.where((t) => t.name == saved);
      id.value = found.isEmpty ? SadaThemeId.quran : found.first;
    } catch (_) {
      id.value = SadaThemeId.quran;
    }
    SadaThemes.activate(SadaThemes.byId(id.value));
  }

  static Future<void> set(SadaThemeId value) async {
    id.value = value;
    SadaThemes.activate(SadaThemes.byId(value));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.name);
    } catch (_) {}
  }

  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
}

class SadaTheme {
  const SadaTheme._();

  static double get radius => SadaThemes.current.radius;
  static double get radiusSmall => SadaThemes.current.radius - 8;
  static double get gap => SadaThemes.current.cardGap;
  static double get pagePadding => SadaThemes.current.pagePadding;

  /// Screens arrive with a short fade and a small lift instead of the default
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

  static ThemeData forId(SadaThemeId id) {
    final set = SadaThemes.byId(id);
    SadaThemes.activate(set);
    return _build(set.palette, set.isDark ? Brightness.dark : Brightness.light);
  }

  static ThemeData light() => forId(SadaThemeId.quran);

  static ThemeData dark() => forId(SadaThemeId.night);

  static ThemeData _build(SadaPalette p, Brightness brightness) {
    SadaColors.palette = p;
    final textTheme = SadaText.theme();
    final base = ThemeData(
      brightness: brightness,
      useMaterial3: true,
      scaffoldBackgroundColor: p.background,
      fontFamily: SadaText.family,
      textTheme: textTheme,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.primary,
        brightness: brightness,
      ).copyWith(
        primary: p.primary,
        onPrimary: p.onPrimary,
        secondary: p.accent,
        onSecondary: p.onPrimary,
        surface: p.surface,
        onSurface: p.text,
        onSurfaceVariant: p.muted,
        error: p.danger,
        onError: p.onPrimary,
        outline: p.border,
        outlineVariant: p.border,
        // Material 3 draws sheets, menus and dialogs from the surface
        // containers. Left to fromSeed they come out of the seed colour and
        // land on a screen in a different shade entirely.
        surfaceContainerLowest: p.background,
        surfaceContainerLow: p.surfaceSoft,
        surfaceContainer: p.surface,
        surfaceContainerHigh: p.surfaceSoft,
        surfaceContainerHighest: p.surface,
        inverseSurface: p.text,
        onInverseSurface: p.background,
        shadow: p.text,
        scrim: p.text,
      ),
    );
    return base.copyWith(
      pageTransitionsTheme: pageTransitions,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: SadaText.display(size: 22, color: p.text),
        iconTheme: IconThemeData(color: p.text),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        labelStyle: SadaText.style(size: 13.5, color: p.muted),
        helperStyle: SadaText.style(size: 11.5, color: p.muted),
        hintStyle: SadaText.style(size: 14, color: p.muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
        border: _border(p.border),
        enabledBorder: _border(p.border),
        focusedBorder: _border(p.primary, width: 1.6),
        errorBorder: _border(p.danger),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 17),
          textStyle: SadaText.style(size: 15, weight: 700, color: p.onPrimary),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSmall + 2)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          textStyle: SadaText.style(size: 13.5, weight: 600, color: p.primary),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: brightness == Brightness.dark ? p.surfaceSoft : p.text,
        contentTextStyle: SadaText.style(
          size: 13,
          color: brightness == Brightness.dark ? p.text : p.onPrimary,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSmall)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        modalBackgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: p.text.withValues(alpha: 0.34),
        dragHandleColor: p.border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: SadaText.display(size: 20, color: p.text),
        contentTextStyle: SadaText.style(size: 13.5, color: p.text, height: 1.7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: p.text.withValues(alpha: 0.12),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSmall)),
      ),
      iconTheme: IconThemeData(color: p.text),
      listTileTheme: ListTileThemeData(
        iconColor: p.muted,
        textColor: p.text,
        titleTextStyle: SadaText.style(size: 14, color: p.text),
        subtitleTextStyle: SadaText.style(size: 11.5, color: p.muted),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        textStyle: SadaText.style(size: 13.5, color: p.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSmall)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.text,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: SadaText.style(size: 11.5, color: p.background),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.primary),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.primary,
        selectionColor: p.primary.withValues(alpha: 0.22),
        selectionHandleColor: p.primary,
      ),
      dividerTheme: DividerThemeData(color: p.border.withValues(alpha: 0.6), thickness: 1),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.onPrimary : p.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.primary : p.border,
        ),
      ),
    );
  }

  static OutlineInputBorder _border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(radiusSmall + 2),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  /// The ground every screen sits on: paper, with the faintest warm wash so a
  /// full page never looks flat.
  static BoxDecoration get gradient => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            SadaColors.background,
            SadaColors.backgroundSoft,
          ],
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


/// The crash card cannot read the chosen theme — it has to draw even when the
/// theme, the fonts or the services are what broke. These five colours are
/// fixed on purpose, and they live here because every colour in the app is
/// declared in this file, not inside a screen.
class SadaCrashPalette {
  const SadaCrashPalette._();

  static const Color ground = Color(0xFF12100D);
  static const Color card = Color(0xFF1D1A15);
  static const Color title = Color(0xFFF4EFE6);
  static const Color body = Color(0xFFB9AE9C);
  static const Color accent = Color(0xFFE8C36A);
}
