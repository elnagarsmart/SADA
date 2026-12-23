import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'audio_files.dart';
import 'storage_failure.dart';

/// Recording files in the Supabase Storage bucket. Kept as the fallback path so
/// the app still works if the B2 function is not configured.
class SupabaseAudioFiles implements AudioFiles {
  SupabaseAudioFiles(this._client, this._bucket);

  final SupabaseClient _client;
  final String _bucket;

  @override
  Future<String> upload({
    required String recordingId,
    required String path,
    required Uint8List bytes,
    required String filename,
    required String contentType,
  }) async {
    try {
      await _client.storage.from(_bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
      return path;
    } on StorageException catch (error) {
      throw StorageFailure(error.error ?? 'storage_error',
          status: int.tryParse(error.statusCode ?? ''));
    }
  }

  @override
  Future<String> listenUrl(String recordingId, {String? path}) => _url(path);

  @override
  Future<String> downloadUrl(String recordingId, {String? path}) => _url(path);

  Future<String> _url(String? path) async {
    if (path == null || path.isEmpty) throw StorageFailure('no_file', status: 404);
    try {
      return await _client.storage.from(_bucket).createSignedUrl(path, 3600);
    } on StorageException catch (error) {
      throw StorageFailure(error.error ?? 'storage_error',
          status: int.tryParse(error.statusCode ?? ''));
    }
  }

  @override
  Future<void> remove(String recordingId, {String? path}) async {
    if (path == null || path.isEmpty) return;
    await _client.storage.from(_bucket).remove([path]);
  }
}
