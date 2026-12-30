import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../config.dart';
import '../open_link.dart';
import '../theme.dart';
import '../widgets/background.dart';
import '../widgets/device_guide.dart';
import '../widgets/glass.dart';
import '../errors.dart';
import '../services/update_service.dart';

/// How he gets in. Code on the email is the default, a password is the other
/// half of the pair, and recovery always comes back through the email.
enum _Mode { code, password, signup, reset }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  /// Set by the lock screen's «مش فاكر كلمة السر؟» so the person lands on the
  /// reset flow instead of having to find it themselves.
  static bool openInReset = false;

  /// Set by a link that lands here to make an account: `/s/<token>` carries
  /// «إنشاء حساب» for whoever just listened to a shared recording.
  static bool openInSignup = false;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  /// The phone flow is built and waiting on the Telegram bot and the code
  /// table. Until both are live the option stays out of the screen, so nobody
  /// taps a button that cannot work.
  static const bool _phoneReady = true;
  final TextEditingController _email = TextEditingController();
  static const List<String> _emailDomains = [
    'gmail.com',
    'yahoo.com',
    'hotmail.com',
    'outlook.com',
  ];

  /// The domain the chips would add, or null when the address in the field
  /// already ends with something else (typed by hand).
  String? get _emailDomain {
    final text = _email.text.trim();
    // Nothing typed yet: Gmail is the default the chips show as chosen, which
    // is also what the app would complete the address with.
    if (text.isEmpty) return 'gmail.com';
    final at = text.indexOf('@');
    if (at <= 0) return 'gmail.com';
    final domain = text.substring(at + 1).toLowerCase();
    return _emailDomains.contains(domain) ? domain : null;
  }

  /// Completes the address with the chosen provider: it keeps whatever the
  /// user typed before the @ and swaps the domain, so a full address that was
  /// typed by hand is never thrown away.
  void _pickDomain(String domain) {
    final text = _email.text.trim();
    final at = text.indexOf('@');
    final local = at > 0 ? text.substring(0, at) : text;
    final next = local.isEmpty ? '@$domain' : '$local@$domain';
    _email.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: local.isEmpty ? 1 : next.length,
      ),
    );
    setState(() {});
  }
  final TextEditingController _code = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _passwordAgain = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  _Mode _mode = _Mode.code;
  /// In the sign-up tab: a new account by phone number instead of email.
  bool _byPhone = false;
  bool _codeStage = false;
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  UpdateInfo? _update;
  String? _info;

  @override
  void initState() {
    super.initState();
    if (AuthScreen.openInReset) {
      AuthScreen.openInReset = false;
      _mode = _Mode.reset;
    } else if (AuthScreen.openInSignup) {
      AuthScreen.openInSignup = false;
      _mode = _Mode.signup;
    }
    _checkUpdate();
  }

  /// The update has to be visible before signing in: someone stuck on an old
  /// build should not have to log in to find out there is a newer one.
  Future<void> _checkUpdate() async {
    final available = await UpdateService.available();
    if (!mounted || available == null) return;
    setState(() => _update = available);
  }

  Widget _updateBanner(UpdateInfo update) {
    final target = updateTargetFor(
      update,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SadaColors.accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(Icons.system_update_alt_rounded, size: 18, color: SadaColors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text('فيه تحديث — ${update.version}',
                style: SadaText.style(size: 13, weight: 600)),
          ),
          FilledButton(
            onPressed: () => openUpdateLink(target.url, reloadInstead: target.reload),
            child: Text(target.label),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _passwordAgain.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _switch(_Mode mode) {
    setState(() {
      _mode = mode;
      _codeStage = false;
      _error = null;
      _info = null;
      _code.clear();
      _password.clear();
      _passwordAgain.clear();
      _phone.clear();
    });
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      if (done != null) setState(() => _info = done);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
        await SadaScope.of(context).auth.sendEmailCode(_email.text);
        if (!mounted) return;
        setState(() {
          _codeStage = true;
          _info = 'بعتنا كود الدخول على بريدك. اكتب الكود اللي وصلك.';
        });
      });

  Future<void> _verify() => _run(() async {
    final auth = SadaScope.of(context).auth;
    if (_mode == _Mode.signup) {
      await auth.confirmSignupCode(_email.text, _code.text);
      if (!mounted) return;
      setState(() {
        _codeStage = false;
        _code.clear();
      });
      return;
    }
    await auth.verifyEmailCode(_email.text, _code.text);
    // A successful sign-in is the moment to hand the credentials to the
    // password manager, so they are offered to be saved.
    TextInput.finishAutofillContext();
  });

  Future<void> _phoneSignupStart() async {
    if (_password.text != _passwordAgain.text) {
      setState(() => _error = 'كلمتا السر مش متطابقتين.');
      return;
    }
    if (_password.text.length < 8) {
      setState(() => _error = 'كلمة السر لازم ٨ حروف على الأقل.');
      return;
    }
    await _run(() async {
      await SadaScope.of(context)
          .auth
          .sendPhoneSignupCode(_phone.text, _password.text);
      if (!mounted) return;
      setState(() {
        _codeStage = true;
        _info = 'بعتنا كود على تليجرام. اكتب الستة أرقام.';
      });
    });
  }

  Future<void> _phoneSignupVerify() => _run(() async {
        await SadaScope.of(context)
            .auth
            .verifyPhoneSignup(_phone.text, _code.text, _password.text);
      });

  Future<void> _signUp() async {
    if (_password.text != _passwordAgain.text) {
      setState(() => _error = 'كلمتا السر مش متطابقتين.');
      return;
    }
    await _run(() async {
      final signedIn =
          await SadaScope.of(context)
              .auth
              .signUp(_email.text, _password.text, phone: _phone.text);
      if (!mounted || signedIn) return;
      // The project sends a six-digit code as well as the link, so the code
      // step is shown straight away; the link keeps working for anyone who
      // opens the mail on another device.
      setState(() {
        _codeStage = true;
        _info = 'بعتنا كود التأكيد على بريدك. اكتبه تحت عشان نفعّل الحساب، أو دوس على اللينك اللي في الرسالة.';
      });
    });
  }

  Future<void> _signInWithPassword() {
    // A phone number signs in on the account its code created: the account's
    // address is the number itself, so the person never sees an email.
    final raw = _email.text.trim();
    final looksLikePhone = RegExp(r'^\+?[\d\s-]{8,}$').hasMatch(raw);
    final identifier = looksLikePhone
        ? 'p${raw.replaceAll(RegExp(r'[^0-9]'), '')}@phone.sada.app'
        : raw;
    return _run(() async {
      await SadaScope.of(context).auth.signInWithPassword(identifier, _password.text);
      TextInput.finishAutofillContext();
    });
  }

  Future<void> _requestReset() => _run(() async {
        await SadaScope.of(context).auth.requestPasswordReset(_email.text);
        if (!mounted) return;
        setState(() {
          _codeStage = true;
          _info = 'بعتنا كود إعادة التعيين على بريدك. اكتب الكود وكلمة السر الجديدة.';
        });
      });

  Future<void> _requestPhoneReset() => _run(() async {
        await SadaScope.of(context).auth.sendPhoneResetCode(_phone.text);
        if (!mounted) return;
        setState(() {
          _codeStage = true;
          _info = 'بعتنا كود على تليجرام. اكتبه وكلمة السر الجديدة.';
        });
      });

  Future<void> _resetWithPhoneCode() async {
    if (_password.text != _passwordAgain.text) {
      setState(() => _error = 'كلمتا السر مش متطابقتين.');
      return;
    }
    await _run(() async {
      await SadaScope.of(context)
          .auth
          .verifyPhoneReset(_phone.text, _code.text, _password.text);
      if (!mounted) return;
      setState(() {
        _codeStage = false;
        _password.clear();
        _passwordAgain.clear();
      });
    });
  }

  Future<void> _resetWithCode() async {
    if (_password.text != _passwordAgain.text) {
      setState(() => _error = 'كلمتا السر مش متطابقتين.');
      return;
    }
    await _run(
        () => SadaScope.of(context)
            .auth
            .resetWithCode(_email.text, _code.text, _password.text),
        done: 'اتغيرت كلمة السر. تقدر تدخل بيها من دلوقتي.');
  }

  String _readable(Object error) =>
      sadaErrorText(error, 'مش قادرين نكمّل الدخول. جرب تاني.');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SadaBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const DeviceGuide(),
                    _brand(),
                    if (_update != null) ...[
                      const SizedBox(height: 16),
                      _updateBanner(_update!),
                    ],
                    const SizedBox(height: 26),
                    GlassCard(
                      padding: const EdgeInsets.all(22),
                      child: AutofillGroup(
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_mode != _Mode.reset) _modeSwitch(),
                          if (_mode != _Mode.reset) const SizedBox(height: 18),
                          _heading(),
                          const SizedBox(height: 16),
                          ..._fields(),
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

  Widget _modeSwitch() {
    Widget tab(_Mode mode, String label, IconData icon) {
      final active = _mode == mode;
      return Expanded(
        child: GestureDetector(
          onTap: _busy ? null : () => _switch(mode),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: active ? SadaColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 17,
                    color: active ? SadaColors.onPrimary : SadaColors.muted),
                const SizedBox(width: 7),
                Text(label,
                    style: SadaText.style(
                        size: 13,
                        weight: 600,
                        color: active ? SadaColors.onPrimary : SadaColors.muted)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: SadaColors.backgroundSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          tab(_Mode.code, 'كود', Icons.mark_email_unread_outlined),
          tab(_Mode.password, 'كلمة سر', Icons.lock_outline_rounded),
          tab(_Mode.signup, 'حساب جديد', Icons.person_add_alt_1_outlined),
        ],
      ),
    );
  }

  Widget _heading() {
    final (title, subtitle) = switch (_mode) {
      _Mode.code => _codeStage
          ? ('اكتب كود الدخول', 'الكود وصل على ${_email.text.trim()}')
          : ('دخول صدى', 'بنبعت كود على بريدك، من غير كلمة سر.'),
      _Mode.password => ('دخول بكلمة السر', 'اكتب بريدك وكلمة السر بتاعتك.'),
      _Mode.signup => _codeStage
          ? (_byPhone
              ? ('أكد رقمك', 'الكود وصل على تليجرام.')
              : ('أكد بريدك', 'الكود وصل على ${_email.text.trim()}'))
          : ('حساب جديد',
              _byPhone
                  ? 'رقم موبايل وكلمة سر، والكود بيوصلك على تليجرام.'
                  : 'بريد وكلمة سر، ونبعتلك كود تأكيد.'),
      _Mode.reset => _codeStage
          ? ('كلمة سر جديدة', 'اكتب الكود اللي وصلك وكلمة السر الجديدة.')
          : ('نسيت كلمة السر',
              _byPhone
                  ? 'نبعت كود على تليجرام، وتحدد كلمة سر جديدة.'
                  : 'نبعت كود على بريدك، وتحدد كلمة سر جديدة.'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: SadaText.display(size: 22)),
        const SizedBox(height: 6),
        Text(subtitle,
            style: SadaText.style(size: 13, color: SadaColors.muted, height: 1.65)),
      ],
    );
  }

  List<Widget> _fields() {
    final emailField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _email,
          autofillHints: const [AutofillHints.email],
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'البريد الإلكتروني',
            hintText: 'name@gmail.com',
            prefixIcon: Icon(Icons.alternate_email_rounded),
          ),
        ),
        const SizedBox(height: 8),
        // Most people here write a Gmail address, and typing "@gmail.com" on a
        // phone keyboard is the slowest part of signing up. The chips complete
        // the domain in one tap; anyone with a different provider types the
        // whole address and the chips are never applied on their own.
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final domain in _emailDomains)
              _EmailDomainChip(
                domain: domain,
                selected: _emailDomain == domain,
                onTap: () => _pickDomain(domain),
              ),
          ],
        ),
      ],
    );
    final codeField = TextField(
      controller: _code,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 10,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(fontSize: 24, letterSpacing: 8),
      decoration: const InputDecoration(
        labelText: 'الكود',
        counterText: '',
        helperText: 'الكود بيوصلك في البريد، اكتب كل أرقامه',
      ),
    );

    Widget passwordField(TextEditingController controller, String label) {
      return TextField(
        controller: controller,
        obscureText: _obscure,
        textDirection: TextDirection.ltr,
        autofillHints: const [AutofillHints.password],
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.lock_outline_rounded),
          suffixIcon: IconButton(
            onPressed: () => setState(() => _obscure = !_obscure),
            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          ),
        ),
      );
    }

    Widget primary(String label, VoidCallback? onTap) => FilledButton(
          onPressed: _busy ? null : onTap,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: _busy
              ? const SizedBox(
                  height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(label),
        );

    if (_mode == _Mode.code) {
      if (!_codeStage) {
        return [emailField, const SizedBox(height: 14), primary('أرسل الكود', _sendCode)];
      }
      return [
        codeField,
        const SizedBox(height: 14),
        primary('دخول', _verify),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _codeStage = false;
                    _code.clear();
                    _info = null;
                  }),
          child: const Text('تغيير البريد أو طلب كود جديد'),
        ),
      ];
    }

    if (_mode == _Mode.signup) {
      if (_codeStage) {
        return [
          codeField,
          const SizedBox(height: 14),
          primary('تأكيد الحساب', _byPhone ? _phoneSignupVerify : _verify),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : () => _switch(_Mode.signup),
            child: const Text('رجوع'),
          ),
        ];
      }
      final chooser = Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _busy ? null : () => setState(() => _byPhone = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: _byPhone ? Colors.transparent : SadaColors.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text('بالإيميل',
                      style: SadaText.style(
                          size: 13,
                          weight: 600,
                          color: _byPhone ? SadaColors.muted : SadaColors.onPrimary)),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: _busy ? null : () => setState(() => _byPhone = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: _byPhone ? SadaColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text('برقم الموبايل',
                      style: SadaText.style(
                          size: 13,
                          weight: 600,
                          color: _byPhone ? SadaColors.onPrimary : SadaColors.muted)),
                ),
              ),
            ),
          ),
        ],
      );

      if (_phoneReady && _byPhone) {
        return [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: SadaColors.backgroundSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: chooser,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'رقم الموبايل',
              prefixIcon: Icon(Icons.phone_iphone_rounded),
              helperText: 'مع كود الدولة، مثال +201012345678',
            ),
          ),
          const SizedBox(height: 12),
          passwordField(_password, 'كلمة السر'),
          const SizedBox(height: 12),
          passwordField(_passwordAgain, 'كلمة السر مرة تانية'),
          const SizedBox(height: 16),
          // Telegram only lets a bot message someone who pressed Start and
          // shared their number, once. So it is shown as one tap, said to be
          // once, with the sending button right under it and an email way out.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: SadaColors.surfaceSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: SadaColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('خطوة واحدة بس، ومرة واحدة', style: SadaText.style(size: 13, weight: 700)),
                const SizedBox(height: 4),
                Text(
                  'افتح البوت ودوس «مشاركة رقمي» مرة واحدة. بعد كده كل كود بيوصلك على تليجرام على طول، من غير ما تفتح البوت تاني.',
                  style: SadaText.style(size: 11.5, color: SadaColors.muted, height: 1.7),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => openUpdateLink(AppConfig.telegramBotUrl),
                  icon: const Icon(Icons.telegram, size: 18),
                  label: const Text('افتح تليجرام وشارك رقمي'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          primary('ابعت الكود على تليجرام', _phoneSignupStart),
          const SizedBox(height: 2),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _byPhone = false),
            child: const Text('مش عايز تليجرام؟ خد الكود على بريدك'),
          ),
        ];
      }

      return [
        if (_phoneReady) ...[
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: SadaColors.backgroundSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: chooser,
          ),
          const SizedBox(height: 14),
        ],
        emailField,
        const SizedBox(height: 12),
        passwordField(_password, 'كلمة السر'),
        const SizedBox(height: 12),
        passwordField(_passwordAgain, 'كلمة السر مرة تانية'),
        const SizedBox(height: 16),
        primary('أنشئ الحساب', _signUp),
        const SizedBox(height: 6),
        Text(
          '٦ خانات على الأقل، أرقام أو حروف. هتلاقي كود تأكيد في بريدك.',
          textAlign: TextAlign.center,
          style: SadaText.style(size: 11.5, color: SadaColors.muted, height: 1.6),
        ),
      ];
    }

    if (_mode == _Mode.password) {
      return [
        emailField,
        const SizedBox(height: 12),
        passwordField(_password, 'كلمة السر'),
        const SizedBox(height: 16),
        primary('دخول', _signInWithPassword),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _busy ? null : () => _switch(_Mode.reset),
          child: const Text('نسيت كلمة السر؟'),
        ),
        Text(
          'لسه مالكش كلمة سر؟ ادخل بالكود، وبعدين حدّدها من «ملفي».',
          textAlign: TextAlign.center,
          style: SadaText.style(size: 11.5, color: SadaColors.muted, height: 1.6),
        ),
      ];
    }

    // Reset: email or phone, then code + new password.
    if (!_codeStage) {
      final chooser = Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _busy ? null : () => setState(() => _byPhone = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: _byPhone ? Colors.transparent : SadaColors.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text('بالإيميل',
                      style: SadaText.style(
                          size: 13,
                          weight: 600,
                          color: _byPhone ? SadaColors.muted : SadaColors.onPrimary)),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: _busy ? null : () => setState(() => _byPhone = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: _byPhone ? SadaColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text('برقم الموبايل',
                      style: SadaText.style(
                          size: 13,
                          weight: 600,
                          color: _byPhone ? SadaColors.onPrimary : SadaColors.muted)),
                ),
              ),
            ),
          ),
        ],
      );
      return [
        if (_phoneReady) ...[
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: SadaColors.backgroundSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: chooser,
          ),
          const SizedBox(height: 14),
        ],
        if (_phoneReady && _byPhone)
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'رقم الموبايل',
              prefixIcon: Icon(Icons.phone_iphone_rounded),
              helperText: 'مع كود الدولة، مثال +201012345678',
            ),
          )
        else
          emailField,
        const SizedBox(height: 14),
        primary('ابعت كود الاستعادة', _byPhone ? _requestPhoneReset : _requestReset),
      ];
    }
    return [
      codeField,
      const SizedBox(height: 12),
      passwordField(_password, 'كلمة السر الجديدة'),
      const SizedBox(height: 12),
      passwordField(_passwordAgain, 'كلمة السر الجديدة مرة تانية'),
      const SizedBox(height: 16),
      primary('احفظ كلمة السر', _byPhone ? _resetWithPhoneCode : _resetWithCode),
      const SizedBox(height: 6),
      TextButton(
        onPressed: _busy ? null : () => _switch(_Mode.code),
        child: const Text('رجوع للدخول'),
      ),
    ];
  }

  Widget _brand() {
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [SadaColors.primary, SadaColors.accent],
            ),
            boxShadow: [
              BoxShadow(color: SadaColors.primary.withValues(alpha: 0.34), blurRadius: 28),
            ],
          ),
          child: Icon(Icons.graphic_eq_rounded, color: SadaColors.onPrimary, size: 38),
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


/// One provider chip under the email field. It reads as a suggestion, not a
/// switch: the selected one is tinted, and tapping it completes the address.
class _EmailDomainChip extends StatelessWidget {
  const _EmailDomainChip({
    required this.domain,
    required this.selected,
    required this.onTap,
  });

  final String domain;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? SadaColors.accent.withValues(alpha: 0.14) : SadaColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? SadaColors.accent.withValues(alpha: 0.55) : SadaColors.border,
          ),
        ),
        child: Text(
          '@$domain',
          textDirection: TextDirection.ltr,
          style: SadaText.style(
            size: 12,
            weight: selected ? 700 : 500,
            color: selected ? SadaColors.accent : SadaColors.muted,
          ),
        ),
      ),
    );
  }
}
