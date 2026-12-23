import 'dart:typed_data';

/// Where the recording files themselves live.
///
/// The app only ever asks for a recording by id, never by a raw storage path,
/// because the server that owns the files also owns the permission check:
/// listening needs the listen permission, downloading needs the download
/// permission, and only the owner can upload.
abstract class AudioFiles {
  /// Uploads the untouched original file for [recordingId].
  /// Returns the storage path the file ended up at.
  Future<String> upload({
    required String recordingId,
    required String path,
    required Uint8List bytes,
    required String filename,
    required String contentType,
  });

  /// Short-lived URL for playing a recording the caller is allowed to hear.
  Future<String> listenUrl(String recordingId, {String? path});

  /// Short-lived URL for downloading the original file.
  Future<String> downloadUrl(String recordingId, {String? path});

  /// Best-effort removal of the stored object. Access is already gone once the
  /// database row is deleted, so a failure here is reported, not fatal.
  Future<void> remove(String recordingId, {String? path});
}
