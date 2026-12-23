import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../storage/audio_files.dart';
import '../storage/storage.dart';

class RecordingsService {
  RecordingsService(this._client);

  final SupabaseClient _client;
  static const Uuid _uuid = Uuid();

  AudioFiles get _audio => Storage.audio(_client);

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

  /// The length stored with a recording, read fresh from its row: a screen can
  /// be handed an object that was built without it.
  Future<int?> durationOf(String id) async {
    final row = await _client
        .from('recordings')
        .select('duration_seconds')
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    return (row['duration_seconds'] as num?)?.toInt();
  }

  /// Uploads the untouched original file and records it.
  /// The row is created first so the storage function can check ownership, and
  /// it is removed again if the upload does not land.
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
    var storagePath = '$uid/$id/$safeName';

    final trimmed = title.trim();
    final row = <String, dynamic>{
      'id': id,
      'owner_id': uid,
      'title': trimmed.isEmpty
          ? 'تسجيل جديد'
          : trimmed.substring(0, trimmed.length > 160 ? 160 : trimmed.length),
      'original_filename': originalFilename,
      'mime_type': mimeType,
      'file_size': bytes.length,
      'storage_path': storagePath,
      'duration_seconds': durationSeconds,
    };

    final inserted = await _client.from('recordings').insert(row).select().single();
    final saved = Map<String, dynamic>.from(inserted);

    try {
      final stored = await _audio.upload(
        recordingId: id,
        path: storagePath,
        bytes: bytes,
        filename: originalFilename,
        contentType: mimeType,
      );
      if (stored.isNotEmpty && stored != storagePath) {
        storagePath = stored;
        await _client.from('recordings').update({'storage_path': stored}).eq('id', id);
        saved['storage_path'] = stored;
      }
    } catch (error) {
      try {
        await _client.from('recordings').delete().eq('id', id);
      } catch (_) {
        // Nothing else to clean up: the row is unreachable without a file.
      }
      rethrow;
    }
    return Recording.fromMap(saved);
  }

  /// Playback link. The server checks the listen permission for the caller.
  Future<String> playUrl(Recording recording) =>
      _audio.listenUrl(recording.id, path: recording.storagePath);

  /// Download link. The server checks the download permission for the caller.
  Future<String> downloadUrl(Recording recording) =>
      _audio.downloadUrl(recording.id, path: recording.storagePath);

  Future<void> rename(Recording recording, String title) async {
    final value = title.trim();
    await _client.from('recordings').update({
      'title': value.isEmpty ? 'تسجيل جديد' : (value.length > 160 ? value.substring(0, 160) : value),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', recording.id);
  }

  Future<void> delete(Recording recording) async {
    try {
      await _audio.remove(recording.id, path: recording.storagePath);
    } catch (_) {
      // Removing the row still removes access; a leftover object is reported, not fatal.
    }
    await _client.from('recordings').delete().eq('id', recording.id);
  }
}
