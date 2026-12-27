import 'package:shared_preferences/shared_preferences.dart';

/// Whether the person wants to be told when a share lands. Kept on the device:
/// it changes how the app behaves here, not what the server stores.
class NotifyPrefs {
  const NotifyPrefs._();

  static const String _key = 'sada_notify_shares';

  static bool enabled = true;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(_key) ?? true;
    } catch (_) {
      enabled = true;
    }
  }

  static Future<void> set(bool value) async {
    enabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }
}
