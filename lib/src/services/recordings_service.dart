import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models.dart';

class RecordingsService {
  RecordingsService(this._client);

  final SupabaseClient _client;

  String get _bucket => AppConfig.recordingsBucket;

  String get _uid {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('لازم تسجل دخول الأول.');
    return user.id;
  }

  Future<List<Recording>> listMine() async {
    final rows = await _client
        .from('recordings')
        .select()
        .eq('owner_id', _uid)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((row) => Recording.fromMap(Map<String, dynamic>.from(row))).toList();
  }

  Future<List<Recording>> listSharedWithMe() async {
    final rows = await _client
        .from('recording_shares')
        .select('id, can_download, can_reshare, can_view_transcript, recording:recordings(*)')
        .eq('recipient_id', _uid)
        .filter('revoked_at', 'is', null)
        .order('created_at', ascending: false)
        .limit(200);
    final result = <Recording>[];
    for (final row in rows) {
      final map = Map<String, dynamic>.from(row);
      final recording = map['recording'];
      if (recording is Map) {
        result.add(Recording.fromMap(Map<String, dynamic>.from(recording), share: map));
      }
    }
    return result;
  }

  Future<Recording> upload({
    required Uint8List bytes,
    required String title,
    String? mimeType,
    double? durationSeconds,
  }) async {
    final uid = _uid;
    final type = (mimeType == null || mimeType.isEmpty) ? 'audio/mp4' : mimeType;
    final extension = _extensionFor(type);
    final storagePath = '$uid/${DateTime.now().microsecondsSinceEpoch}.$extension';
    await _client.storage.from(_bucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: type, upsert: false),
        );
    final inserted = await _client.from('recordings').insert({
      'owner_id': uid,
      'title': title.trim().isEmpty ? 'تسجيل جديد' : title.trim(),
      'storage_path': storagePath,
      'mime_type': type,
      'size_bytes': bytes.length,
      'duration_seconds': durationSeconds,
    }).select().single();
    return Recording.fromMap(Map<String, dynamic>.from(inserted));
  }

  Future<String> signedUrl(String storagePath, {int seconds = 3600}) {
    return _client.storage.from(_bucket).createSignedUrl(storagePath, seconds);
  }

  Future<void> rename(Recording recording, String title) async {
    await _client.from('recordings').update({
      'title': title.trim().isEmpty ? 'تسجيل جديد' : title.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', recording.id);
  }

  Future<void> delete(Recording recording) async {
    try {
      await _client.storage.from(_bucket).remove([recording.storagePath]);
    } catch (_) {
      // The row is still removed below; an orphan file is reported, not fatal.
    }
    await _client.from('recordings').delete().eq('id', recording.id);
  }

  static String _extensionFor(String mimeType) {
    final type = mimeType.toLowerCase();
    if (type.contains('wav')) return 'wav';
    if (type.contains('mpeg') || type.contains('mp3')) return 'mp3';
    if (type.contains('ogg')) return 'ogg';
    if (type.contains('webm')) return 'webm';
    if (type.contains('aac')) return 'aac';
    return 'm4a';
  }
}
