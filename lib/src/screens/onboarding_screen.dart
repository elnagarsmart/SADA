import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import '../theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.profile, required this.onSaved});

  final Profile? profile;
  final VoidCallback onSaved;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final TextEditingController _username;
  late final TextEditingController _displayName;
  bool _busy = false;
  String? _error;
  String? _usernameState;

  @override
  void initState() {
    super.initState();
    _username = TextEditingController(text: widget.profile?.username ?? '');
    _displayName = TextEditingController(text: widget.profile?.displayName ?? '');
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final username = _username.text.trim();
    final displayName = _displayName.text.trim();
    if (username.length < 3) {
      setState(() => _error = 'اسم المستخدم لازم ٣ حروف على الأقل.');
      return;
    }
    if (username.contains(' ')) {
      setState(() => _error = 'اسم المستخدم من غير مسافات.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final services = SadaScope.of(context);
      final available = await services.profiles.isUsernameAvailable(username);
      if (!available) {
        if (mounted) {
          setState(() {
            _error = 'اسم المستخدم محجوز. جرب اسم تاني.';
            _busy = false;
          });
        }
        return;
      }
      await services.profiles.saveProfile(
        username: username,
        displayName: displayName.isEmpty ? username : displayName,
      );
      if (!mounted) return;
      widget.onSaved();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('كمّل ملفك الشخصي',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    const Text(
                      'اسم المستخدم بيظهر لأصدقائك وهو اللي بيخليهم يلاقوك.',
                      style: TextStyle(color: SadaColors.muted, fontSize: 13, height: 1.6),
                    ),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _username,
                      textDirection: TextDirection.ltr,
                      onChanged: (_) => setState(() => _usernameState = null),
                      decoration: const InputDecoration(
                        labelText: 'اسم المستخدم',
                        prefixText: '@',
                        helperText: 'حروف وأرقام من غير مسافات، ٣ إلى ٢٤ حرفًا',
                      ),
                    ),
                    if (_usernameState != null) ...[
                      const SizedBox(height: 6),
                      Text(_usernameState!,
                          style: const TextStyle(color: SadaColors.accent, fontSize: 12)),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      controller: _displayName,
                      decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                      child: _busy
                          ? const SizedBox(
                              height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('حفظ ومتابعة'),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: SadaColors.danger, fontSize: 12)),
                    ],
                    const SizedBox(height: 18),
                    TextButton(
                      onPressed: () => SadaScope.of(context).auth.signOut(),
                      child: const Text('خروج من الحساب'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
