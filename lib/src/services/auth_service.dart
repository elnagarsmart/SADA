import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService(this._client);

  final SupabaseClient _client;

  User? get currentUser => _client.auth.currentUser;

  Stream<AuthState> get changes => _client.auth.onAuthStateChange;

  Future<void> sendEmailCode(String email) async {
    final value = email.trim();
    if (value.isEmpty || !value.contains('@')) {
      throw const AuthException('اكتب بريد إلكتروني صحيح.');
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
      throw const AuthException('الكود مش مقبول. جرب تاني أو اطلب كود جديد.');
    }
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
