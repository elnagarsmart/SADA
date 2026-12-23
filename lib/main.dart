import 'package:flutter/material.dart';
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

class SadaApp extends StatelessWidget {
  const SadaApp({super.key, required this.configured});

  final bool configured;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SADA | صدى',
      debugShowCheckedModeBanner: false,
      theme: SadaTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: configured ? const SadaRoot() : const MissingConfigScreen(),
    );
  }
}
