import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../storage/audio_files.dart';
import '../storage/storage.dart';
import '../storage/storage_failure.dart';

class RecordingsService {
  RecordingsService(this._client, {AudioFiles Function(SupabaseClient)? audio})
      : _audioOverride = audio;

  final SupabaseClient _client;

  /// Lets a test hand in a storage that fails on purpose, so the guard that
  /// refuses to keep a row without its audio can be exercised for real.
  final AudioFiles Function(SupabaseClient)? _audioOverride;
  static const Uuid _uuid = Uuid();

  AudioFiles get _audio => _audioOverride?.call(_client) ?? Storage.audio(_client);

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
    // A pending share has no readable recording yet: the policy only lets an
    // active recipient read the row. Show the request from the share row and the
    // owner's profile instead, with a placeholder title, so the person can still
    // accept or decline it. The real title appears once they accept.
    final hiddenOwners = shares
        .where((share) => byId[share['recording_id']] == null)
        .map((share) => share['owner_id'] as String)
        .toSet()
        .toList();
    final owners = hiddenOwners.isEmpty
        ? <String, Map<String, dynamic>>{}
        : {
            for (final row in await _client
                .from('profiles')
                .select('id, username, display_name')
                .inFilter('id', hiddenOwners))
              (Map<String, dynamic>.from(row)['id'] as String):
                  Map<String, dynamic>.from(row)
          };
    final result = <Recording>[];
    for (final share in shares) {
      final recording = byId[share['recording_id']];
      if (recording != null) {
        result.add(Recording.fromMap(recording, share: share));
        continue;
      }
      final owner = owners[share['owner_id'] as String];
      final handle = (owner?['username'] as String?)?.trim();
      final name = (owner?['display_name'] as String?)?.trim();
      final label = (handle != null && handle.isNotEmpty)
          ? '@$handle'
          : ((name != null && name.isNotEmpty) ? name : 'صاحب التسجيل');
      result.add(Recording.fromMap({
        'id': share['recording_id'],
        'owner_id': share['owner_id'],
        'title': 'تسجيل من $label',
        'storage_path': '',
        'created_at': share['created_at'],
      }, share: share));
    }
    return result;
  }

  /// Rewrites the notes block of a recording (the collector, reader and date
  /// live inside it), leaving the audio untouched.
  Future<void> updateDescription(String id, String description) async {
    await _client.from('recordings').update({
      'description': description,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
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
    String? description,
  }) async {
    final uid = _uid;
    final id = _uuid.v4();
    // An Arabic name is all non-word characters to this pattern, so
    // «الاثنين ١٧.٢٠مغرب.m4a» became a key of nothing but underscores. The
    // key stays plain and stable; the name he typed is kept in
    // original_filename and shown from there.
    final cleaned = originalFilename
        .replaceAll(RegExp(r'[^\w.\-]'), '_')
        .replaceAll(RegExp(r'_{2,}'), '_')
        .replaceAll(RegExp(r'^[_.]+'), '');
    final safeName = cleaned.length < 5 ? 'audio.m4a' : cleaned;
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
      if ((description ?? '').trim().isNotEmpty) 'description': description!.trim(),
    };

    final inserted = await _client.from('recordings').insert(row).select().single();
    final saved = Map<String, dynamic>.from(inserted);

    try {
      final stored = await _audio.upload(
        recordingId: id,
        path: storagePath,
        bytes: bytes,
        // The key, not the display name: the server sanitises what it is given,
        // and an Arabic name reaches it as a row of underscores.
        filename: safeName,
        contentType: mimeType,
      );
      if (stored.isNotEmpty && stored != storagePath) {
        storagePath = stored;
        await _client.from('recordings').update({'storage_path': stored}).eq('id', id);
        saved['storage_path'] = stored;
      }
      // The upload call can return before the object is really there. A
      // recording that cannot be fetched back is not saved, and saying it is
      // leaves a row with no sound — which is exactly what people saw as
      // «الملف الأصلي مش موجود».
      final probe = await _audio.listenUrl(id, path: storagePath);
      final response = await http.get(Uri.parse(probe));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw StorageFailure('upload_not_stored', status: response.statusCode);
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

  /// A cover image for one recording. The path starts with the owner's id so
  /// the covers bucket policy keeps it readable only by the owner and the
  /// people the recording is actively shared with.
  Future<String> uploadCover(
    Recording recording,
    Uint8List bytes,
    String extension,
  ) async {
    final path = '$_uid/recordings/${recording.id}/cover.$extension';
    await Storage.covers(_client).upload(
          path,
          bytes,
          contentType: extension == 'png' ? 'image/png' : 'image/jpeg',
          upsert: true,
        );
    await _client.from('recordings').update({
      'cover_path': path,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', recording.id);
    return path;
  }

  Future<String> coverUrl(String path, {int seconds = 3600}) =>
      Storage.covers(_client).signedUrl(path, seconds: seconds);

  /// Saves the part of the file that counts as the recording. Null end means
  /// the whole rest of the file; 0 / null is the full length again.
  Future<void> setTrim(
    Recording recording, {
    required int startMs,
    required int? endMs,
  }) async {
    await _client.from('recordings').update({
      'trim_start_ms': startMs,
      'trim_end_ms': endMs,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', recording.id);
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
      await _audio.remove(recording.id, path: recording.storagePath);
    } catch (_) {
      // Removing the row still removes access; a leftover object is reported, not fatal.
    }
    await _client.from('recordings').delete().eq('id', recording.id);
  }
}
