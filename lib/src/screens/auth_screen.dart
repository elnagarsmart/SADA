import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../theme.dart';
import '../widgets/glass.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _codeStage = false;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SadaScope.of(context).auth.sendEmailCode(_email.text);
      if (!mounted) return;
      setState(() {
        _codeStage = true;
        _info = 'بعتنا كود الدخول على بريدك. اكتب الكود اللي وصلك.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SadaScope.of(context).auth.verifyEmailCode(_email.text, _code.text);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _readable(Object error) {
    final text = error.toString();
    if (text.contains('Invalid login credentials')) return 'بيانات الدخول غير صحيحة.';
    if (text.contains('Email not confirmed')) return 'البريد لسه متأكدش.';
    if (text.contains('rate limit') || text.contains('Too many')) {
      return 'حاولت كتير في وقت قصير. استنى شوية وجرب تاني.';
    }
    if (text.contains('AuthException')) {
      return text.replaceFirst('AuthException(message: ', '').replaceFirst(')', '');
    }
    return text;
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
                    _brand(),
                    const SizedBox(height: 32),
                    GlassCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: Column(
                              key: ValueKey(_codeStage),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  _codeStage ? 'اكتب كود الدخول' : 'دخول صدى',
                                  style: SadaText.display(size: 22),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _codeStage
                                      ? 'الكود وصل على ${_email.text.trim()}'
                                      : 'بنبعت كود على بريدك، من غير كلمة سر.',
                                  style: SadaText.style(
                                      size: 13, color: SadaColors.muted, height: 1.65),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (!_codeStage) ...[
                            TextField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                labelText: 'البريد الإلكتروني',
                                prefixIcon: Icon(Icons.alternate_email_rounded),
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _busy ? null : _sendCode,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                              ),
                              child: _busy
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('أرسل الكود'),
                            ),
                          ] else ...[
                            TextField(
                              controller: _code,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              maxLength: 10,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              style: const TextStyle(fontSize: 24, letterSpacing: 8),
                              decoration: const InputDecoration(
                                labelText: 'كود الدخول',
                                counterText: '',
                                helperText: 'الكود بيوصلك في البريد، اكتب كل أرقامه',
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _busy ? null : _verify,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                              ),
                              child: _busy
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('دخول'),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () {
                                      setState(() {
                                        _codeStage = false;
                                        _code.clear();
                                        _info = null;
                                      });
                                    },
                              child: const Text('تغيير البريد أو طلب كود جديد'),
                            ),
                          ],
                          if (_info != null) ...[
                            const SizedBox(height: 10),
                            Text(_info!,
                                style: SadaText.style(
                                    size: 12.5, color: SadaColors.accent, height: 1.6)),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 10),
                            Text(_error!,
                                style: SadaText.style(
                                    size: 12.5, color: SadaColors.danger, height: 1.6)),
                          ],
                        ],
                      ),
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

  Widget _brand() {
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [SadaColors.primary, SadaColors.accent],
            ),
            boxShadow: const [BoxShadow(color: Color(0x554B8DFF), blurRadius: 28)],
          ),
          child: const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 38),
        ),
        const SizedBox(height: 16),
        Text('صدى', style: SadaText.display(size: 40, height: 1.2)),
        const SizedBox(height: 2),
        Text('S A D A',
            style: SadaText.style(
                size: 11, weight: 600, color: SadaColors.accent, letterSpacing: 2)),
        const SizedBox(height: 8),
        Text('سجّل صوتك، شاركه مع اللي تثق فيهم',
            textAlign: TextAlign.center,
            style: SadaText.style(size: 12.5, color: SadaColors.muted, height: 1.6)),
      ],
    );
  }
}
