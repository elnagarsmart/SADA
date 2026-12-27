import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

class AuthService {
  AuthService(this._client);

  final SupabaseClient _client;

  User? get currentUser => _client.auth.currentUser;

  Stream<AuthState> get changes => _client.auth.onAuthStateChange;

  Future<void> sendEmailCode(String email) async {
    final value = email.trim();
    if (value.isEmpty || !value.contains('@')) {
      throw AuthException('اكتب بريد إلكتروني صحيح.');
    }
    await _client.auth.signInWithOtp(email: value);
  }

  Future<void> verifyEmailCode(String email, String code) async {
    final response = await _client.auth.verifyOTP(
      type: OtpType.email,
      email: email.trim(),
      token: code.trim(),
    );
    if (response.session == null) {
      throw AuthException('الكود مش مقبول. جرب تاني أو اطلب كود جديد.');
    }
  }

  /// The other way in: email and password, for people who would rather not
  /// wait for a code every time.
  Future<void> signInWithPassword(String email, String password) async {
    final value = email.trim();
    if (value.isEmpty || !value.contains('@')) {
      throw AuthException('اكتب بريد إلكتروني صحيح.');
    }
    if (password.isEmpty) throw AuthException('اكتب كلمة السر.');
    await _client.auth.signInWithPassword(email: value, password: password);
  }

  /// Creates an account. Supabase answers with a session when the project
  /// signs people in straight away, and with no session when it wants the
  /// emailed code first; the caller shows the code step in that case.
  Future<bool> signUp(String email, String password, {String? phone}) async {
    final value = email.trim();
    if (value.isEmpty || !value.contains('@')) {
      throw AuthException('اكتب بريد إلكتروني صحيح.');
    }
    if (password.trim().length < 6) {
      throw AuthException('كلمة السر لازم ٦ خانات على الأقل.');
    }
    final digits = (phone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    final response = await _client.auth.signUp(
      email: value,
      password: password,
      data: digits.isEmpty ? null : {'phone': digits},
    );
    return response.session != null;
  }

  /// Confirms a brand-new account with the code from the signup email.
  /// Supabase issues those tokens as type=signup; some projects answer to the
  /// generic email type instead, so the second one is the fallback.
  Future<void> confirmSignupCode(String email, String code) async {
    final value = email.trim();
    final token = code.trim();
    if (token.length < 6) throw AuthException('اكتب الكود اللي في الرسالة.');
    AuthResponse response;
    try {
      response = await _client.auth
          .verifyOTP(type: OtpType.signup, email: value, token: token);
    } on AuthException {
      response = await _client.auth
          .verifyOTP(type: OtpType.email, email: value, token: token);
    }
    if (response.session == null) {
      throw AuthException('الكود مش مقبول. جرب تاني أو اطلب كود جديد.');
    }
  }

  /// Sends the recovery code through SADA's own SMTP. The mail template
  /// carries {{ .Token }}, so what arrives is a code, not a link.
  Future<void> requestPasswordReset(String email) async {
    final value = email.trim();
    if (value.isEmpty || !value.contains('@')) {
      throw AuthException('اكتب بريد إلكتروني صحيح.');
    }
    await _client.auth.resetPasswordForEmail(value);
  }

  /// Checks the recovery code and sets the new password in one step: the code
  /// creates a session, then the session is what changes the password.
  Future<void> resetWithCode(String email, String code, String password) async {
    if (password.trim().length < 6) {
      throw AuthException('كلمة السر لازم ٦ خانات على الأقل.');
    }
    final response = await _client.auth.verifyOTP(
      type: OtpType.recovery,
      email: email.trim(),
      token: code.trim(),
    );
    if (response.session == null) {
      throw AuthException('الكود مش مقبول. جرب تاني أو اطلب كود جديد.');
    }
    await _client.auth.updateUser(UserAttributes(password: password));
  }

  /// Sets or changes the password for the signed-in account.
  Future<void> changePassword(String password) async {
    if (password.trim().length < 6) {
      throw AuthException('كلمة السر لازم ٦ خانات على الأقل.');
    }
    await _client.auth.updateUser(UserAttributes(password: password));
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  /// Deletes the account on the server, then signs out locally. The server
  /// checks the typed username and refuses while any recording is still
  /// actively shared, so nobody loses access without being told first.
  Future<void> deleteAccount(String username) async {
    try {
      await _client.functions.invoke(
        'delete-account',
        body: {'confirm_username': username.trim().toLowerCase()},
      );
    } on FunctionException catch (error) {
      final details = error.details;
      final code = details is Map ? details['error'] as String? : null;
      throw AuthException(switch (code) {
        'confirm_mismatch' => 'الاسم اللي كتبته مش مطابق لاسم المستخدم بتاعك.',
        'active_shares' => 'فيه تسجيلات لسه متشاركة. ألغي المشاركة الأول وبعدين احذف الحساب.',
        'not_configured' => 'خدمة الحذف مش متظبطة على السيرفر.',
        _ => 'مش قادر أحذف الحساب دلوقتي. جرّب تاني.',
      });
    }
    await _client.auth.signOut();
  }

  // ---- Phone sign-up, with the code delivered on Telegram ----
  //
  // The code itself is generated and checked by the sada-otp function; the app
  // only ever sends the number, the password and what the person typed. A
  // wrong or expired code comes back as a sentence he can act on.

  Future<Map<String, dynamic>> _otp(String action, Map<String, Object?> body) async {
    final res = await http.post(
      Uri.parse('${AppConfig.supabaseUrl}/functions/v1/sada-otp'),
      headers: {
        'Content-Type': 'application/json',
        'apikey': AppConfig.supabaseAnonKey,
        'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
      },
      body: jsonEncode({'action': action, ...body}),
    );
    Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      data = const {};
    }
    if (res.statusCode >= 400) {
      throw AuthException(_otpMessage(data['error']?.toString()));
    }
    return data;
  }

  String _otpMessage(String? code) {
    switch (code) {
      case 'telegram_not_linked':
        return 'الرقم ده مش مربوط بتليجرام. افتح بوت صدى على تليجرام، دوس «مشاركة رقمي»، وبعدين جرّب تاني.';
      case 'locked':
        return 'محاولات كتير. جرّب تاني بعد ١٥ دقيقة.';
      case 'expired':
        return 'الكود انتهت صلاحيته. اطلب كود جديد.';
      case 'wrong_code':
        return 'الكود مش صح. جرّب تاني.';
      case 'already_used':
        return 'الكود ده اتستخدم. اطلب كود جديد.';
      case 'account_exists':
        return 'الرقم ده عنده حساب بالفعل. ادخل بكلمة السر.';
      case 'weak_password':
        return 'كلمة السر لازم ٨ حروف على الأقل.';
      case 'bad_phone':
        return 'اكتب رقم موبايل صح مع كود الدولة، مثال +201012345678.';
      case 'no_account':
        return 'مفيش حساب بالرقم ده.';
      case 'send_failed':
        return 'التليجرام مش راضي يبعت الكود دلوقتي. جرّب تاني بعد شوية.';
      default:
        return 'حصلت مشكلة. جرّب تاني.';
    }
  }

  /// Sends a six-digit code to the number's Telegram chat.
  Future<void> sendPhoneSignupCode(String phone, String password) async {
    await _otp('signup_code', {'phone': phone.trim(), 'password': password});
  }

  /// Checks the code, creates the account and signs him in.
  Future<void> verifyPhoneSignup(String phone, String code, String password) async {
    final data = await _otp('signup_verify', {
      'phone': phone.trim(),
      'code': code.trim(),
      'password': password,
    });
    await _adoptSession(data['session']);
  }

  Future<void> sendPhoneResetCode(String phone) async {
    await _otp('reset_code', {'phone': phone.trim()});
  }

  Future<void> verifyPhoneReset(String phone, String code, String password) async {
    final data = await _otp('reset_verify', {
      'phone': phone.trim(),
      'code': code.trim(),
      'password': password,
    });
    await _adoptSession(data['session']);
  }

  Future<void> _adoptSession(Object? session) async {
    if (session is! Map) return;
    final refresh = session['refresh_token']?.toString();
    if (refresh == null || refresh.isEmpty) return;
    await _client.auth.setSession(refresh);
  }
}
