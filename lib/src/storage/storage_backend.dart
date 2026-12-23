import 'dart:typed_data';

/// The only surface the app uses for files, so moving from Supabase Storage to
/// any S3-compatible provider is a change of implementation, not of the app.
abstract class StorageBackend {
  Future<void> upload(String path, Uint8List bytes, {required String contentType, bool upsert = false});

  Future<String> signedUrl(String path, {int seconds = 3600});

  Future<void> remove(Iterable<String> paths);
}
