import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/config.dart';
import 'src/platform/session.dart';
import 'src/platform/web_back.dart';
import 'src/widgets/sada_navigator_observer.dart';
import 'src/services/notify_prefs.dart';
import 'src/theme.dart';

Future<void> main() async {
  // A release build has no red error screen: an exception while the first
  // frame is built leaves a blank grey page and no way to know why. These
  // three hooks turn that blank page into a readable Arabic card that says
  // what broke, so one screenshot is enough to fix it.
  runZonedGuarded(_start, (error, stack) {
    debugPrint('SADA zone error: $error\n$stack');
  });
}

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (details) => SadaCrashScreen(
        message: details.exceptionAsString(),
        stack: details.stack?.toString() ?? '',
      );
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('SADA error: ${details.exceptionAsString()}\n${details.stack}');
    // Keep the last failure where the crash screen can show it even when the
    // widget that threw was thrown away by the framework.
    SadaCrashScreen.lastError = details.exceptionAsString();
  };
  try {
    await _boot();
  } catch (error, stack) {
    // A failure before runApp is the one case the error widget cannot cover:
    // nothing has been mounted yet, so the screen would stay blank forever.
    debugPrint('SADA boot error: $error\n$stack');
    runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SadaCrashScreen(message: '$error', stack: '$stack'),
    ));
  }
}

Future<void> _boot() async {
  var configured = false;
  if (AppConfig.isConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
    );
    configured = true;
    // A sign-in link can hand the session back in the URL; take it before the UI loads.
    final refreshToken = takeUrlRefreshToken();
    if (refreshToken != null) {
      try {
        await Supabase.instance.client.auth.setSession(refreshToken);
      } catch (_) {
        // A stale link just falls back to the sign-in screen.
      }
    }
  }
  await SadaThemeMode.load();
  await NotifyPrefs.load();
  runApp(SadaApp(configured: configured));
}

/// What a person sees instead of a blank page: the exception in one line and
/// the first three lines of the stack, on the app's own colours.
class SadaCrashScreen extends StatelessWidget {
  const SadaCrashScreen({super.key, required this.message, required this.stack});

  static String? lastError;

  final String message;
  final String stack;

  @override
  Widget build(BuildContext context) {
    final lines = stack
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .take(3)
        .join('\n');
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: SadaCrashPalette.ground,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline_rounded,
                    color: SadaCrashPalette.accent, size: 40),
                const SizedBox(height: 14),
                const Text(
                  'حصل خطأ في التطبيق',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: SadaCrashPalette.title,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'ابعت صورة الشاشة دي للمطور — فيها سبب المشكلة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: SadaCrashPalette.body, fontSize: 13),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: SadaCrashPalette.card,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      lines.isEmpty ? message : '$message\n\n$lines',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.left,
                      style: const TextStyle(
                        color: SadaCrashPalette.accent,
                        fontSize: 11.5,
                        height: 1.5,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SadaApp extends StatefulWidget {
  const SadaApp({super.key, required this.configured});

  final bool configured;

  @override
  State<SadaApp> createState() => _SadaAppState();
}

class _SadaAppState extends State<SadaApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  SadaServices? _services;

  @override
  void initState() {
    super.initState();
    if (widget.configured) {
      _services = SadaServices(Supabase.instance.client);
    }
    if (webBackSupported) {
      // A browser back press pops one of our own screens; only the home screen
      // is allowed to hand the person back to the browser.
      webBackInit(() {
        final nav = _navigatorKey.currentState;
        if (nav != null && nav.canPop()) nav.maybePop();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SadaThemeId>(
      valueListenable: SadaThemeMode.id,
      builder: (context, _, __) => _buildApp(context),
    );
  }

  Widget _buildApp(BuildContext context) {
    final navigatorKey = _navigatorKey;
    final themeId = SadaThemeMode.id.value;
    final themeSet = SadaThemes.byId(themeId);
    // The status bar and the page ground follow the theme, so no white band
    // and no white flash before the first frame.
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: themeSet.palette.background,
        statusBarIconBrightness:
            themeSet.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: themeSet.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: themeSet.palette.background,
        systemNavigationBarIconBrightness:
            themeSet.isDark ? Brightness.light : Brightness.dark,
      ),
    );
    final app = MaterialApp(
      // Colours are read from the palette directly, not from Theme.of, so a
      // theme swap must snap in one frame; the default cross-fade leaves text
      // in the old palette over the new ground for a moment.
      themeAnimationDuration: Duration.zero,
      navigatorKey: navigatorKey,
      navigatorObservers: [SadaNavigatorObserver()],
      title: 'SADA | صدى',
      debugShowCheckedModeBanner: false,
      theme: SadaTheme.forId(themeId),
      // The app speaks Arabic: system strings too (back button, copy/paste
      // menu, date pickers), not just what we wrote ourselves.
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: widget.configured ? const SadaRoot() : const MissingConfigScreen(),
    );
    final services = _services;
    if (services == null) return app;
    return SadaScope(services: services, child: app);
  }
}
