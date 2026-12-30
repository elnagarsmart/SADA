import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'platform/biometrics.dart';
import 'services/app_lock.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/auth_service.dart';
import 'services/friends_service.dart';
import 'services/groups_service.dart';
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
    groups = GroupsService(_client);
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
  late final GroupsService groups;
  final SupabaseClient _client;

  /// The client the services speak through, for the few callers that need it
  /// directly (the upload log writes its own small rows).
  SupabaseClient get client => _client;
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
          // A link can ask for the sign-up tab: `?screen=signup` comes from the
          // share page, where someone just listened and may want their own.
          if (Uri.base.queryParameters['screen'] == 'signup') {
            AuthScreen.openInSignup = true;
          }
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
                            'مش قادرين نحمّل ملفك الشخصي. جرب تاني.'),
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
        return _AppLockGate(
          uid: SadaScope.of(context).uid ?? '',
          child: HomeScreen(profile: profile),
        );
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
        child: Center(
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

/// Asks for the device fingerprint before the home screen shows, when the
/// account turned that on in the profile. A device without biometrics, or a
/// cancelled prompt, never traps anyone: signing in again always works.
class _AppLockGate extends StatefulWidget {
  const _AppLockGate({required this.uid, required this.child});

  final String uid;
  final Widget child;

  @override
  State<_AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<_AppLockGate> {
  bool _checking = true;
  bool _locked = false;
  bool _asking = false;
  int _failed = 0;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    if (widget.uid.isEmpty) {
      if (mounted) setState(() => _checking = false);
      return;
    }
    final wanted = await AppLock.enabled(widget.uid);
    if (!wanted) {
      if (mounted) setState(() => _checking = false);
      return;
    }
    final supported = await biometricsSupported();
    if (!mounted) return;
    if (!supported) {
      setState(() => _checking = false);
      return;
    }
    setState(() {
      _checking = false;
      _locked = true;
    });
    await _ask();
  }

  Future<void> _ask() async {
    if (_asking) return;
    setState(() => _asking = true);
    bool ok = false;
    try {
      // A prompt that never comes back used to leave every button on this
      // screen disabled — that is how the app locked a person out of their own
      // account. It can never block for longer than this again.
      ok = await biometricsPrompt('افتح صدى ببصمتك أو بوجهك', userId: widget.uid)
          .timeout(const Duration(seconds: 25), onTimeout: () => false);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      if (ok) {
        _locked = false;
      } else {
        _failed++;
      }
    });
    // Three failed tries and the lock gives up on this device: the account is
    // never worth losing over a fingerprint sensor.
    if (!ok && _failed >= 3) {
      await AppLock.setEnabled(widget.uid, false);
      if (mounted) setState(() => _locked = false);
    }
  }

  /// Every exit from this screen goes through here, and none of them can be
  /// blocked by a prompt that is still running.
  Future<void> _leave({bool toReset = false}) async {
    if (toReset) AuthScreen.openInReset = true;
    try {
      await SadaScope.of(context).auth.signOut();
    } catch (_) {
      // Even a failed sign-out must not keep the screen shut.
      if (mounted) setState(() => _locked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_locked) return widget.child;
    return Scaffold(
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: SadaColors.primary.withValues(alpha: 0.16),
                    ),
                    child: Icon(Icons.fingerprint_rounded,
                        size: 46, color: SadaColors.accent),
                  ),
                  const SizedBox(height: 20),
                  Text('صدى مقفول', style: SadaText.display(size: 24)),
                  const SizedBox(height: 8),
                  Text(
                    'افتح ببصمتك أو بوجهك عشان تكمل.',
                    textAlign: TextAlign.center,
                    style: SadaText.style(size: 13, color: SadaColors.muted, height: 1.7),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _asking ? null : _ask,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: Text(_asking ? 'بنفتح...' : 'افتح بالبصمة'),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => _leave(),
                    child: const Text('الدخول بكلمة السر'),
                  ),
                  TextButton(
                    onPressed: () => _leave(toReset: true),
                    child: const Text('مش فاكر كلمة السر؟'),
                  ),
                  TextButton(
                    onPressed: () => _leave(),
                    child: const Text('تسجيل الخروج'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
