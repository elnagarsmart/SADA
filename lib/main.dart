import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/config.dart';
import 'src/platform/session.dart';
import 'src/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  runApp(SadaApp(configured: configured));
}

class SadaApp extends StatefulWidget {
  const SadaApp({super.key, required this.configured});

  final bool configured;

  @override
  State<SadaApp> createState() => _SadaAppState();
}

class _SadaAppState extends State<SadaApp> {
  SadaServices? _services;

  @override
  void initState() {
    super.initState();
    if (widget.configured) {
      _services = SadaServices(Supabase.instance.client);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'SADA | صدى',
      debugShowCheckedModeBanner: false,
      theme: SadaTheme.dark(),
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
