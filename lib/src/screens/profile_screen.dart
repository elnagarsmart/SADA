import 'package:flutter/material.dart';

import '../app.dart';
import '../models.dart';
import '../theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _bio = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final profile = await SadaScope.of(context).profiles.mine();
      if (!mounted) return;
      setState(() {
        _username.text = profile?.username ?? '';
        _displayName.text = profile?.displayName ?? '';
        _bio.text = profile?.bio ?? '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final services = SadaScope.of(context);
      final current = await services.profiles.mine();
      final username = _username.text.trim();
      if (current?.username != username) {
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
      }
      await services.profiles.saveProfile(
        username: username,
        displayName: _displayName.text,
        bio: _bio.text,
      );
      if (!mounted) return;
      setState(() => _notice = 'تم حفظ التغييرات.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = SadaScope.of(context).auth.currentUser?.email ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('ملفي')),
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(email,
                        style: const TextStyle(color: SadaColors.muted, fontSize: 12)),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _username,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'اسم المستخدم',
                        prefixText: '@',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _displayName,
                      decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _bio,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'نبذة قصيرة'),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16)),
                      child: _busy
                          ? const SizedBox(
                              height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('حفظ'),
                    ),
                    if (_notice != null) ...[
                      const SizedBox(height: 10),
                      Text(_notice!, style: const TextStyle(color: SadaColors.accent, fontSize: 12)),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: const TextStyle(color: SadaColors.danger, fontSize: 12)),
                    ],
                    const SizedBox(height: 26),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              await SadaScope.of(context).auth.signOut();
                              if (context.mounted) Navigator.of(context).pop();
                            },
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('خروج'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
