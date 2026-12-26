import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'pending_files.dart';

class PendingUploads {
  String _key(String uid) => 'sada.pending.$uid';

  Future<List<Map<String, dynamic>>> list(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(uid));
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _save(String uid, List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_key(uid), jsonEncode(items))) {
      throw StateError('تعذر حفظ قائمة المزامنة.');
    }
  }

  Future<void> enqueue(String uid, Uint8List bytes, {
    required String title, required String filename, required String mimeType, int? duration,
  }) async {
    final id = const Uuid().v4();
    await saveOriginal(uid, id, bytes);
    final items = await list(uid);
    items.add({'id': id, 'title': title, 'filename': filename, 'mimeType': mimeType, 'duration': duration});
    await _save(uid, items);
  }

  Future<Uint8List> bytes(String uid, String id) => readOriginal(uid, id);

  Future<void> complete(String uid, String id) async {
    final items = await list(uid);
    await _save(uid, items.where((item) => item['id'] != id).toList());
    // The original file remains on the device after synchronization.
  }
}
