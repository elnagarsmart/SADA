import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import '../theme.dart';
import '../errors.dart';
import '../widgets/background.dart';
import '../widgets/glass.dart';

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
  List<String> _suggestions = const [];
  Timer? _check;

  Future<void> _loadSuggestions(String base) async {
    final list = await SadaScope.of(context).profiles.suggestUsernames(base);
    if (!mounted) return;
    setState(() => _suggestions = list);
  }

  /// Says whether the handle is free while he types, so he does not find out
  /// only after pressing save.
  void _watchUsername(String value) {
    final username = value.trim().toLowerCase();
    setState(() => _usernameState = null);
    _check?.cancel();
    if (username.length < 3) return;
    _check = Timer(const Duration(milliseconds: 500), () async {
      try {
        final free = await SadaScope.of(context).profiles.isUsernameAvailable(username);
        if (!mounted || _username.text.trim().toLowerCase() != username) return;
        setState(() {
          _usernameState = free ? 'متاح ✓' : 'محجوز، جرب غيره';
          if (free) _suggestions = const [];
        });
        if (!free) await _loadSuggestions(username);
      } catch (_) {
        // A failed check is not worth a red line; saving checks again anyway.
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _username = TextEditingController(text: widget.profile?.username ?? '');
    _displayName = TextEditingController(text: widget.profile?.displayName ?? '');
    final email = SadaScope.of(context).auth.currentUser?.email ?? '';
    if (_displayName.text.trim().isEmpty && email.contains('@')) {
      final handle = email.split('@').first.split('+').last;
      _displayName.text = handle;
    }
  }

  @override
  void dispose() {
    _check?.cancel();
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
        await _loadSuggestions(username);
        if (mounted) {
          setState(() {
            _error = 'اسم المستخدم محجوز. اختار واحد من الاقتراحات.';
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
      setState(() => _error = sadaErrorText(error, 'مش قادرين نعمل الحساب. جرب تاني.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = SadaScope.of(context).auth.currentUser?.email ?? '';
    return Scaffold(
      body: SadaBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [SadaColors.primary, SadaColors.accent],
                          ),
                          boxShadow: [
                            BoxShadow(
                                color: SadaColors.primary.withValues(alpha: 0.32),
                                blurRadius: 26),
                          ],
                        ),
                        child: Icon(Icons.graphic_eq_rounded,
                            color: SadaColors.onPrimary, size: 32),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('أهلاً بيك في صدى',
                        textAlign: TextAlign.center, style: SadaText.display(size: 26)),
                    const SizedBox(height: 4),
                    Text(
                      'خطوتين صغيرين وتبقى جاهز تسجل وتشارك.',
                      textAlign: TextAlign.center,
                      style: SadaText.style(size: 12.5, color: SadaColors.muted, height: 1.7),
                    ),
                    if (email.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(email,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                          style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                    ],
                    const SizedBox(height: 20),
                    GlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('اسم المستخدم',
                              style: SadaText.style(size: 12.5, weight: 600)),
                          const SizedBox(height: 4),
                          Text('ده اللي أصدقاؤك بيلاقوك بيه.',
                              style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _username,
                            textDirection: TextDirection.ltr,
                            onChanged: _watchUsername,
                            decoration: const InputDecoration(
                              hintText: 'marwan',
                              prefixText: '@',
                              helperText: 'حروف وأرقام من غير مسافات، ٣ إلى ٣٠ حرفًا',
                            ),
                          ),
                          if (_usernameState != null) ...[
                            const SizedBox(height: 6),
                            Text(_usernameState!,
                                style: SadaText.style(
                                    size: 12.5,
                                    weight: 600,
                                    color: _usernameState!.startsWith('متاح')
                                        ? SadaColors.success
                                        : SadaColors.danger)),
                          ],
                          if (_suggestions.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text('اقتراحات جاهزة',
                                style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final name in _suggestions)
                                  ActionChip(
                                    label: Text('@$name'),
                                    onPressed: () {
                                      _username.text = name;
                                      _usernameState = 'متاح ✓';
                                      _suggestions = const [];
                                      setState(() {});
                                    },
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text('الاسم الظاهر',
                              style: SadaText.style(size: 12.5, weight: 600)),
                          const SizedBox(height: 4),
                          Text('الاسم اللي بيظهر جوه التطبيق.',
                              style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _displayName,
                            decoration: const InputDecoration(hintText: 'مروان'),
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _busy ? null : _save,
                            style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16)),
                            child: _busy
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2))
                                : const Text('حفظ ومتابعة'),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(_error!,
                                style: SadaText.style(size: 12.5, color: SadaColors.danger)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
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
