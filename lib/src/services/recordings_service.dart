import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import '../models.dart';

class RecordingsService {
  RecordingsService(this._client);

  final SupabaseClient _client;
  static const Uuid _uuid = Uuid();

  String get _bucket => AppConfig.audioBucket;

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

  /// Shares addressed to me that I have not closed: pending and active.
  Future<List<Recording>> listSharedWithMe() async {
    final rows = await _client
        .from('recording_shares')
        .select()
        .eq('recipient_id', _uid)
        .inFilter('status', ['pending', 'active'])
        .order('created_at', ascending: false)
        .limit(200);
    if (rows.isEmpty) return const [];
    final shares = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    final ids = shares.map((share) => share['recording_id'] as String).toSet().toList();
    final recordings = await _client.from('recordings').select().inFilter('id', ids);
    final byId = {
      for (final row in recordings)
        (Map<String, dynamic>.from(row)['id'] as String): Map<String, dynamic>.from(row)
    };
    final result = <Recording>[];
    for (final share in shares) {
      final recording = byId[share['recording_id']];
      if (recording == null) continue;
      result.add(Recording.fromMap(recording, share: share));
    }
    return result;
  }

  /// Uploads the untouched original file and records it.
  /// Storage path follows the bucket policy: <uid>/<recording id>/<file name>.
  Future<Recording> upload({
    required Uint8List bytes,
    required String title,
    required String originalFilename,
    required String mimeType,
    int? durationSeconds,
  }) async {
    final uid = _uid;
    final id = _uuid.v4();
    final safeName = originalFilename.replaceAll(RegExp(r'[^\w.\-]'), '_');
    final storagePath = '$uid/$id/$safeName';
    await _client.storage.from(_bucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
    try {
      final inserted = await _client.from('recordings').insert({
        'id': id,
        'owner_id': uid,
        'title': title.trim().isEmpty ? 'تسجيل جديد' : title.trim().substring(0, title.trim().length > 160 ? 160 : title.trim().length),
        'original_filename': originalFilename,
        'mime_type': mimeType,
        'file_size': bytes.length,
        'storage_path': storagePath,
        'duration_seconds': durationSeconds,
      }).select().single();
      return Recording.fromMap(Map<String, dynamic>.from(inserted));
    } catch (error) {
      await _client.storage.from(_bucket).remove([storagePath]);
      rethrow;
    }
  }

  Future<String> signedUrl(String storagePath, {int seconds = 3600}) {
    return _client.storage.from(_bucket).createSignedUrl(storagePath, seconds);
  }

  Future<void> rename(Recording recording, String title) async {
    final value = title.trim();
    await _client.from('recordings').update({
      'title': value.isEmpty ? 'تسجيل جديد' : (value.length > 160 ? value.substring(0, 160) : value),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', recording.id);
  }

  Future<void> delete(Recording recording) async {
    try {
      await _client.storage.from(_bucket).remove([recording.storagePath]);
    } catch (_) {
      // Removing the row still removes access; a leftover object is reported, not fatal.
    }
    await _client.from('recordings').delete().eq('id', recording.id);
  }
}
