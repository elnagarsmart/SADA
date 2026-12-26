import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import 'profile_service.dart';

/// Thrown when the person already has a live share for this recording.
class AlreadySharedException implements Exception {
  const AlreadySharedException();
}

class ShareService {
  ShareService(this._client, this._profiles);

  final SupabaseClient _client;
  final ProfileService _profiles;

  String get _uid {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('لازم تسجل دخول الأول.');
    return user.id;
  }

  /// Shares of one recording that are still open (pending or active).
  Future<List<ShareEntry>> sharesFor(Recording recording) async {
    final rows = await _client
        .from('recording_shares')
        .select()
        .eq('recording_id', recording.id)
        .inFilter('status', ['pending', 'active'])
        .order('created_at', ascending: false);
    final profiles = await _profiles.byIds(
      rows.map((row) => Map<String, dynamic>.from(row)['recipient_id'] as String),
    );
    return rows.map((row) {
      final map = Map<String, dynamic>.from(row);
      return ShareEntry.fromMap(
        map,
        recipient: profiles[map['recipient_id'] as String],
      );
    }).toList();
  }

  /// The owner shares with a friend. The share starts pending until the friend accepts.
  /// A duplicate key means a live share already exists for that person.
  Future<void> share({
    required Recording recording,
    required String recipientId,
    bool canListen = true,
    bool canDownload = false,
    bool canViewTranscript = false,
    bool canReshare = false,
  }) async {
    try {
      await _insertShare(
        recording: recording,
        recipientId: recipientId,
        canListen: canListen,
        canDownload: canDownload,
        canViewTranscript: canViewTranscript,
        canReshare: canReshare,
      );
      unawaited(_notify(recipientId, recording.id));
    } on PostgrestException catch (error) {
      if (error.code == '23505') throw const AlreadySharedException();
      rethrow;
    }
  }

  Future<void> _insertShare({
    required Recording recording,
    required String recipientId,
    required bool canListen,
    required bool canDownload,
    required bool canViewTranscript,
    required bool canReshare,
  }) {
    return _client.from('recording_shares').insert({
      'recording_id': recording.id,
      'owner_id': recording.ownerId,
      'shared_by_id': _uid,
      'recipient_id': recipientId,
      'status': 'pending',
      'can_listen': canListen,
      'can_download': canDownload,
      'can_view_transcript': canViewTranscript,
      'can_reshare': canReshare,
    });
  }

  /// A recipient who was allowed to re-share passes the recording on.
  Future<void> reshare({
    required Recording recording,
    required String parentShareId,
    required String recipientId,
    bool canListen = true,
    bool canDownload = false,
    bool canViewTranscript = false,
    bool canReshare = false,
  }) async {
    await _client.from('recording_shares').insert({
      'recording_id': recording.id,
      'owner_id': recording.ownerId,
      'shared_by_id': _uid,
      'parent_share_id': parentShareId,
      'recipient_id': recipientId,
      'status': 'pending',
      'can_listen': canListen,
      'can_download': canDownload,
      'can_view_transcript': canViewTranscript,
      'can_reshare': canReshare,
    });
    unawaited(_notify(recipientId, recording.id));
  }

  /// Tells the recipient's devices through the one function that sends
  /// notifications. A share must not fail because push is off or the function
  /// is not deployed yet, so this never throws.
  Future<void> _notify(String recipientId, String recordingId) async {
    try {
      await _client.functions.invoke('notify-user', body: {
        'recipient_id': recipientId,
        'recording_id': recordingId,
      });
    } catch (_) {
      // In-app Realtime/poll still tells them the share exists.
    }
  }

  /// The recipient accepts or declines a pending share.
  Future<void> respond(ShareEntry share, bool accept) async {
    await _client
        .from('recording_shares')
        .update({'status': accept ? 'active' : 'declined'}).eq('id', share.id);
  }

  /// The owner (or the person who passed it on) closes the share.
  /// Revoking a share must also cut off everyone it was reshared to. The rows
  /// that came from it point back through parent_share_id, so the whole subtree
  /// is revoked with it; without this a reshared recipient keeps its own active
  /// row and the storage function still hands them the file.
  Future<void> revoke(String shareId) async {
    await _client.from('recording_shares').update({'status': 'revoked'}).eq('id', shareId);
    var parents = <String>[shareId];
    for (var depth = 0; depth < 8; depth++) {
      final rows = await _client
          .from('recording_shares')
          .select('id')
          .inFilter('parent_share_id', parents);
      final children = rows
          .map((row) => Map<String, dynamic>.from(row)['id'] as String)
          .toList();
      if (children.isEmpty) break;
      await _client
          .from('recording_shares')
          .update({'status': 'revoked'}).inFilter('id', children);
      parents = children;
    }
  }

  Future<void> updatePermissions(
    String shareId, {
    required bool canListen,
    required bool canDownload,
    required bool canViewTranscript,
    required bool canReshare,
  }) async {
    await _client.from('recording_shares').update({
      'can_listen': canListen,
      'can_download': canDownload,
      'can_view_transcript': canViewTranscript,
      'can_reshare': canReshare,
    }).eq('id', shareId);
  }
}
