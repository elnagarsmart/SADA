import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

class ProfileService {
  ProfileService(this._client);

  final SupabaseClient _client;

  Future<Profile?> mine() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _client.from('profiles').select().eq('id', uid).maybeSingle();
    if (row == null) return null;
    return Profile.fromMap(Map<String, dynamic>.from(row));
  }

  Future<bool> isUsernameAvailable(String username) async {
    final value = username.trim();
    if (value.length < 3) return false;
    final rows = await _client.from('profiles').select('id').ilike('username', value).limit(1);
    return rows.isEmpty;
  }

  Future<void> saveProfile({
    required String username,
    required String displayName,
    String? bio,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('لازم تسجل دخول الأول.');
    await _client.from('profiles').update({
      'username': username.trim(),
      'display_name': displayName.trim(),
      'bio': (bio ?? '').trim().isEmpty ? null : bio!.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', uid);
  }

  /// Uploads a new profile picture and stores its path on the profile.
  Future<String> uploadAvatar(Uint8List bytes, String extension) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('لازم تسجل دخول الأول.');
    final path = '$uid/avatar.$extension';
    await _client.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: extension == 'png' ? 'image/png' : 'image/jpeg',
            upsert: true,
          ),
        );
    await _client.from('profiles').update({
      'avatar_path': path,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', uid);
    return path;
  }

  String publicAvatarUrl(String path) {
    return _client.storage.from('avatars').getPublicUrl(path);
  }

  Future<List<Profile>> search(String query) async {
    final value = query.trim();
    if (value.length < 2) return const [];
    final rows = await _client.rpc('search_profiles', params: {'p_query': value});
    return (rows as List)
        .map((row) => Profile.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  Future<Map<String, Profile>> byIds(Iterable<String> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return {};
    final rows = await _client.from('profiles').select().inFilter('id', unique);
    final result = <String, Profile>{};
    for (final row in rows) {
      final profile = Profile.fromMap(Map<String, dynamic>.from(row));
      result[profile.id] = profile;
    }
    return result;
  }
}
