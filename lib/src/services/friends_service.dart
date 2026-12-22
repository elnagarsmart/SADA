import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import 'profile_service.dart';

class FriendsService {
  FriendsService(this._client, this._profiles);

  final SupabaseClient _client;
  final ProfileService _profiles;

  String get _uid {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('لازم تسجل دخول الأول.');
    return user.id;
  }

  Future<List<FriendEntry>> load() async {
    final uid = _uid;
    final rows = await _client
        .from('friendships')
        .select()
        .or('requester_id.eq.$uid,addressee_id.eq.$uid')
        .order('created_at', ascending: false)
        .limit(300);
    final otherIds = <String>{};
    for (final row in rows) {
      final map = Map<String, dynamic>.from(row);
      final requester = map['requester_id'] as String;
      final addressee = map['addressee_id'] as String;
      otherIds.add(requester == uid ? addressee : requester);
    }
    final profiles = await _profiles.byIds(otherIds);
    final entries = <FriendEntry>[];
    for (final row in rows) {
      final map = Map<String, dynamic>.from(row);
      final requester = map['requester_id'] as String;
      final addressee = map['addressee_id'] as String;
      final otherId = requester == uid ? addressee : requester;
      final profile = profiles[otherId];
      if (profile == null) continue;
      entries.add(FriendEntry(
        friendshipId: map['id'] as String,
        status: (map['status'] as String?) ?? 'pending',
        profile: profile,
        incoming: addressee == uid,
      ));
    }
    return entries;
  }

  Future<void> sendRequest(String targetId) async {
    await _client.from('friendships').insert({
      'requester_id': _uid,
      'addressee_id': targetId,
      'status': 'pending',
    });
  }

  Future<void> respond(String friendshipId, bool accept) async {
    await _client.from('friendships').update({
      'status': accept ? 'accepted' : 'declined',
      'responded_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', friendshipId);
  }

  Future<void> remove(String friendshipId) async {
    await _client.from('friendships').delete().eq('id', friendshipId);
  }
}
