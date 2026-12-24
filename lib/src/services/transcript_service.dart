import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

class TranscriptService {
  TranscriptService(this._client);

  final SupabaseClient _client;

  /// The client this service talks through, for calls that live in an
  /// extension next to it.
  SupabaseClient get client => _client;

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

/// The machine transcription is not switched on yet: the server has no key.
class TranscribeNotConfigured implements Exception {
  const TranscribeNotConfigured();
}

/// The recording is too long for the provider in one go.
class TranscribeTooLarge implements Exception {
  const TranscribeTooLarge();
}

extension TranscriptTranscribe on TranscriptService {
  /// Asks the server to transcribe this recording and returns how many
  /// segments it wrote. Only the owner of a recording can do this.
  Future<int> transcribe(String recordingId) async {
    try {
      final response = await client.functions.invoke(
        'transcribe',
        body: {'recording_id': recordingId},
      );
      final data = response.data;
      final map = data is Map ? data : const {};
      return (map['segments'] as num?)?.toInt() ?? 0;
    } on FunctionException catch (error) {
      final details = error.details;
      final code = details is Map ? details['error'] as String? : null;
      // A missing function answers 404; that is the same news as a missing key:
      // the feature is not switched on yet, and saying "no connection" would
      // blame the person's network for our own gap.
      if (code == 'not_configured' || error.status == 404) {
        throw const TranscribeNotConfigured();
      }
      if (code == 'too_large') throw const TranscribeTooLarge();
      rethrow;
    }
  }
}
