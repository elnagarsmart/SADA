import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «اسمعلها بعدين» — the recordings someone saved to hear later.
///
/// The list is kept on the device, not in the database: it is a personal
/// reminder, and saving it locally means it works before the network does and
/// never shows up on anyone else's screen. Newest saves come first.
class ListenLater extends ChangeNotifier {
  ListenLater._();

  static final ListenLater instance = ListenLater._();

  static const String storageKey = 'listen_later_ids';

  List<String> _ids = const [];
  bool _loaded = false;

  List<String> get ids => _ids;
  bool get isLoaded => _loaded;
  int get count => _ids.length;

  bool contains(String recordingId) => _ids.contains(recordingId);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _ids = List<String>.unmodifiable(prefs.getStringList(storageKey) ?? const []);
    _loaded = true;
    notifyListeners();
  }

  /// Saves or unsaves [recordingId] and reports the new state: true when it is
  /// now waiting to be heard.
  Future<bool> toggle(String recordingId) async {
    final next = _ids.toList();
    final adding = !next.remove(recordingId);
    if (adding) next.insert(0, recordingId);
    await _write(next);
    return adding;
  }

  Future<void> remove(String recordingId) async {
    if (!_ids.contains(recordingId)) return;
    final next = _ids.toList()..remove(recordingId);
    await _write(next);
  }

  /// Drops ids that no longer exist (a deleted recording, or one unshared).
  Future<void> keepOnly(Set<String> existingIds) async {
    final next = _ids.where(existingIds.contains).toList();
    if (next.length == _ids.length) return;
    await _write(next);
  }

  Future<void> clear() => _write(const []);

  Future<void> _write(List<String> next) async {
    _ids = List<String>.unmodifiable(next);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (next.isEmpty) {
      await prefs.remove(storageKey);
    } else {
      await prefs.setStringList(storageKey, next);
    }
  }
}
