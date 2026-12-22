import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import 'profile_service.dart';

class ShareService {
  ShareService(this._client, this._profiles);

  final SupabaseClient _client;
  final ProfileService _profiles;

  String get _uid {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('لازم تسجل دخول الأول.');
    return user.id;
  }

  Future<List<ShareEntry>> sharesFor(Recording recording) async {
    final rows = await _client
        .from('recording_shares')
        .select()
        .eq('recording_id', recording.id)
        .filter('revoked_at', 'is', null)
        .order('created_at', ascending: false);
    final profiles = await _profiles.byIds(
      rows.map((row) => Map<String, dynamic>.from(row)['recipient_id'] as String),
    );
    return rows.map((row) {
      final map = Map<String, dynamic>.from(row);
      final recipientId = map['recipient_id'] as String;
      return ShareEntry(
        id: map['id'] as String,
        recordingId: map['recording_id'] as String,
        recipient: profiles[recipientId],
        canStream: (map['can_stream'] as bool?) ?? true,
        canDownload: (map['can_download'] as bool?) ?? false,
        canViewTranscript: (map['can_view_transcript'] as bool?) ?? false,
        canReshare: (map['can_reshare'] as bool?) ?? false,
        createdAt: DateTime.tryParse((map['created_at'] as String?) ?? ''),
      );
    }).toList();
  }

  Future<void> share({
    required Recording recording,
    required String recipientId,
    bool canDownload = false,
    bool canViewTranscript = false,
    bool canReshare = false,
  }) async {
    await _client.from('recording_shares').insert({
      'recording_id': recording.id,
      'owner_id': recording.ownerId,
      'shared_by': _uid,
      'recipient_id': recipientId,
      'can_stream': true,
      'can_download': canDownload,
      'can_view_transcript': canViewTranscript,
      'can_reshare': canReshare,
    });
  }

  Future<void> updatePermissions(
    String shareId, {
    required bool canDownload,
    required bool canViewTranscript,
    required bool canReshare,
  }) async {
    await _client.from('recording_shares').update({
      'can_download': canDownload,
      'can_view_transcript': canViewTranscript,
      'can_reshare': canReshare,
    }).eq('id', shareId);
  }

  Future<void> revoke(String shareId) async {
    await _client.from('recording_shares').update({
      'revoked_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', shareId);
  }
}
