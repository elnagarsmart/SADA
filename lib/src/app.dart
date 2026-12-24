import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/auth_service.dart';
import 'services/friends_service.dart';
import 'services/notifications.dart';
import 'services/offline_cache.dart';
import 'errors.dart';
import 'services/profile_service.dart';
import 'services/recordings_service.dart';
import 'services/share_service.dart';
import 'services/transcript_service.dart';
import 'theme.dart';

class SadaServices {
  SadaServices(this._client)
      : auth = AuthService(_client),
        profiles = ProfileService(_client),
        recordings = RecordingsService(_client),
        transcripts = TranscriptService(_client),
        notifications = NotificationCenter(_client),
        offline = OfflineCache() {
    friends = FriendsService(_client, profiles);
    shares = ShareService(_client, profiles);
  }

  final AuthService auth;
  final ProfileService profiles;
  final RecordingsService recordings;
  final TranscriptService transcripts;
  final OfflineCache offline;
  final NotificationCenter notifications;

  /// The signed-in user's id, for anything kept on the device per account.
  String? get uid => _client.auth.currentUser?.id;
  late final FriendsService friends;
  late final ShareService shares;
  final SupabaseClient _client;
}

class SadaScope extends InheritedWidget {
  const SadaScope({super.key, required this.services, required super.child});

  final SadaServices services;

  static SadaServices of(BuildContext context) {
    // findAncestorWidgetOfExactType also works from initState, where the
    // dependency-based lookup returns null and used to crash the screen.
    final scope = context.getInheritedWidgetOfExactType<SadaScope>() ??
        context.findAncestorWidgetOfExactType<SadaScope>();
    if (scope == null) {
      throw StateError('SadaScope is missing above this widget');
    }
    return scope.services;
  }

  @override
  bool updateShouldNotify(SadaScope oldWidget) => oldWidget.services != services;
}

class SadaRoot extends StatelessWidget {
  const SadaRoot({super.key});

  @override
  Widget build(BuildContext context) {
    // The scope lives above MaterialApp, so pushed screens find it too.
    final services = SadaScope.of(context);
    return StreamBuilder<AuthState>(
      stream: services.auth.changes,
      builder: (context, snapshot) {
        final user = services.auth.currentUser;
        if (user == null) {
          return const AuthScreen();
        }
        return _ProfileGate(key: ValueKey(user.id));
      },
    );
  }
}

class _ProfileGate extends StatefulWidget {
  const _ProfileGate({super.key});

  @override
  State<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<_ProfileGate> {
  late Future<Profile?> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  /// An expired or unreadable session is not a broken screen: sign out so the
  /// app falls back to the sign-in screen with a plain sentence.
  Future<Profile?> _load() async {
    try {
      return await SadaScope.of(context).profiles.mine();
    } catch (error) {
      if (sadaIsAuthError(error)) {
        await SadaScope.of(context).auth.signOut();
      }
      rethrow;
    }
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Profile?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                        sadaErrorText(snapshot.error!,
                            'تعذر تحميل الملف الشخصي. جرب تاني.'),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _reload, child: const Text('إعادة المحاولة')),
                  ],
                ),
              ),
            ),
          );
        }
        final profile = snapshot.data;
        if (profile == null || !profile.isComplete) {
          return OnboardingScreen(profile: profile, onSaved: _reload);
        }
        return HomeScreen(profile: profile);
      },
    );
  }
}

class MissingConfigScreen extends StatelessWidget {
  const MissingConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: SadaTheme.gradient,
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.settings_suggest_outlined, size: 48, color: SadaColors.muted),
                SizedBox(height: 16),
                Text(
                  'التطبيق محتاج إعداد قاعدة البيانات.\n'
                  'البناء لازم يتعمل مع SUPABASE_URL و SUPABASE_ANON_KEY.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
