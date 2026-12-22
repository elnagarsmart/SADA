import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

class TranscriptService {
  TranscriptService(this._client);

  final SupabaseClient _client;

  String get _uid {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('لازم تسجل دخول الأول.');
    return user.id;
  }

  Future<List<TranscriptSegment>> forRecording(String recordingId) async {
    final rows = await _client
        .from('transcript_segments')
        .select()
        .eq('recording_id', recordingId)
        .order('start_seconds', ascending: true);
    return rows.map((row) => TranscriptSegment.fromMap(Map<String, dynamic>.from(row))).toList();
  }

  Future<void> addSegment({
    required String recordingId,
    required String content,
    double startSeconds = 0,
    double? endSeconds,
  }) async {
    await _client.from('transcript_segments').insert({
      'recording_id': recordingId,
      'owner_id': _uid,
      'content': content.trim(),
      'start_seconds': startSeconds,
      'end_seconds': endSeconds,
    });
  }

  Future<void> deleteSegment(String id) async {
    await _client.from('transcript_segments').delete().eq('id', id);
  }
}
