import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'storage_backend.dart';

class SupabaseStorage implements StorageBackend {
  SupabaseStorage(this._client, this._bucket);

  final SupabaseClient _client;
  final String _bucket;

  @override
  Future<void> upload(String path, Uint8List bytes, {required String contentType, bool upsert = false}) {
    return _client.storage.from(_bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: upsert),
        );
  }

  @override
  Future<String> signedUrl(String path, {int seconds = 3600}) {
    return _client.storage.from(_bucket).createSignedUrl(path, seconds);
  }

  @override
  Future<void> remove(Iterable<String> paths) async {
    final list = paths.toList();
    if (list.isEmpty) return;
    await _client.storage.from(_bucket).remove(list);
  }
}
