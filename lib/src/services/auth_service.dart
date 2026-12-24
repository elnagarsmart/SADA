import 'package:supabase_flutter/supabase_flutter.dart';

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
}
