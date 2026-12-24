import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';

/// The last list the app managed to load.
class CachedList {
  const CachedList({required this.mine, required this.incoming, this.savedAt});

  final List<Recording> mine;
  final List<Recording> incoming;
  final DateTime? savedAt;

  bool get isEmpty => mine.isEmpty && incoming.isEmpty;
}

/// Keeps the recordings list on the device so opening the app without a
/// connection shows his recordings instead of an error. The cache is a copy for
/// reading only: nothing is written back to the server from it, and every
/// successful load replaces it.
class OfflineCache {
  static String _key(String uid) => 'sada.list.$uid';

  Future<void> save(String uid, List<Recording> mine, List<Recording> incoming) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(uid),
      jsonEncode({
        'saved_at': DateTime.now().toUtc().toIso8601String(),
        'mine': mine.map((recording) => recording.toMap()).toList(),
        'incoming': incoming.map((recording) => recording.toMap()).toList(),
      }),
    );
  }

  Future<CachedList?> load(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(uid));
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      List<Recording> read(Object? value) => (value as List? ?? const [])
          .map((entry) => Recording.fromCache(Map<String, dynamic>.from(entry as Map)))
          .toList();
      return CachedList(
        mine: read(map['mine']),
        incoming: read(map['incoming']),
        savedAt: DateTime.tryParse((map['saved_at'] as String?) ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clear(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(uid));
  }
}
