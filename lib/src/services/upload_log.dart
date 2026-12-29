import 'package:supabase_flutter/supabase_flutter.dart';

import '../storage/upload_queue.dart';

/// Writes every upload attempt where the person running the service can read it.
///
/// The device keeps its own copy; this one is how a failure on someone's phone
/// can be diagnosed without asking them to do anything. The table allows an
/// insert and a read of your own rows, nothing else, and the detail is trimmed
/// so a long server message cannot become a wall of text.
class UploadLog {
  UploadLog(this._client);

  final SupabaseClient _client;

  static const int _detailLimit = 500;

  Future<void> record(UploadTask task) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      await _client.from('upload_attempts').insert({
        'user_id': uid,
        'task_id': task.id,
        'size_bytes': task.sizeBytes,
        'seconds': task.durationSeconds,
        'attempt': task.attempts,
        'state': task.state.name,
        if (task.errorCode != null) 'code': task.errorCode,
        'error_detail': task.statusText.length > _detailLimit
            ? task.statusText.substring(0, _detailLimit)
            : task.statusText,
      });
    } catch (_) {
      // The device copy already has it; a log that cannot be sent is not a loss.
    }
  }
}
