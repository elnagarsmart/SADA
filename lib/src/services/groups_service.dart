import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

/// Groups live in `share_groups`, one row per group with its member ids. Every
/// new recording is offered to each auto-share group by writing ordinary share
/// rows, so the recipient side needs no new code.
class GroupsService {
  GroupsService(this._client);

  final SupabaseClient _client;

  String get _uid {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('لازم تسجل دخول الأول.');
    return user.id;
  }

  Future<List<ShareGroup>> mine() async {
    final rows = await _client
        .from('share_groups')
        .select()
        .eq('owner_id', _uid)
        .order('created_at', ascending: true)
        .limit(100);
    return rows
        .map((row) => ShareGroup.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<ShareGroup> create({
    required String name,
    required List<String> memberIds,
    bool autoShare = true,
    bool canDownload = true,
    bool canViewTranscript = true,
    bool canReshare = false,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw StateError('اكتب اسم للمجموعة.');
    final row = await _client
        .from('share_groups')
        .insert({
          'owner_id': _uid,
          'name': trimmed,
          'member_ids': memberIds,
          'auto_share': autoShare,
          'can_download': canDownload,
          'can_view_transcript': canViewTranscript,
          'can_reshare': canReshare,
        })
        .select()
        .single();
    return ShareGroup.fromMap(Map<String, dynamic>.from(row));
  }

  Future<void> update(ShareGroup group) async {
    await _client.from('share_groups').update({
      'name': group.name.trim(),
      'member_ids': group.memberIds,
      'auto_share': group.autoShare,
      'can_download': group.canDownload,
      'can_view_transcript': group.canViewTranscript,
      'can_reshare': group.canReshare,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', group.id);
  }

  Future<void> remove(String id) async {
    await _client.from('share_groups').delete().eq('id', id);
  }

  /// Sends a fresh recording to every auto-share group. Returns how many people
  /// it reached, so the screen can say so in one short line.
  Future<int> shareToGroups(String recordingId) async {
    final uid = _uid;
    final groups = (await mine()).where((group) => group.autoShare).toList();
    if (groups.isEmpty) return 0;
    final rows = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final group in groups) {
      for (final member in group.memberIds) {
        if (member == uid || !seen.add('${group.id}:$member')) continue;
        rows.add({
          'recording_id': recordingId,
          'owner_id': uid,
          'shared_by_id': uid,
          'recipient_id': member,
          'status': 'pending',
          'can_listen': true,
          'can_download': group.canDownload,
          'can_view_transcript': group.canViewTranscript,
          'can_reshare': group.canReshare,
        });
      }
    }
    if (rows.isEmpty) return 0;
    final reached = <String>{};
    for (final row in rows) {
      try {
        await _client.from('recording_shares').insert(row);
        reached.add(row['recipient_id'] as String);
      } catch (_) {
        // Someone already has this recording shared with them: that is fine,
        // the rest of the group still gets it.
      }
    }
    return reached.length;
  }
}
