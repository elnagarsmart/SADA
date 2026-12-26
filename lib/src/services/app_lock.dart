import 'package:shared_preferences/shared_preferences.dart';

/// Whether this device should ask for a fingerprint before showing the app.
/// Kept per account, so signing in as someone else never inherits the lock.
class AppLock {
  static String _key(String uid) => 'biometric_lock_$uid';

  static Future<bool> enabled(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(uid)) ?? false;
  }

  static Future<void> setEnabled(String uid, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value) {
      await prefs.setBool(_key(uid), true);
    } else {
      await prefs.remove(_key(uid));
    }
  }
}
