import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

class TranscriptService {
  TranscriptService(this._client);

  final SupabaseClient _client;

  Future<List<TranscriptSegment>> forRecording(String recordingId) async {
    final rows = await _client
        .from('transcript_segments')
        .select()
        .eq('recording_id', recordingId)
        .order('start_ms', ascending: true);
    return rows.map((row) => TranscriptSegment.fromMap(Map<String, dynamic>.from(row))).toList();
  }

  Future<void> addSegment({
    required String recordingId,
    required String text,
    required int startMs,
    int? endMs,
    String source = 'manual',
  }) async {
    final value = text.trim();
    if (value.isEmpty) return;
    await _client.from('transcript_segments').insert({
      'recording_id': recordingId,
      'text': value,
      'start_ms': startMs < 0 ? 0 : startMs,
      'end_ms': endMs,
      'source': source,
    });
  }

  Future<void> deleteSegment(String id) async {
    await _client.from('transcript_segments').delete().eq('id', id);
  }
}
