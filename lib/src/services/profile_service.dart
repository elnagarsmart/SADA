import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models.dart';

class ProfileService {
  ProfileService(this._client);

  final SupabaseClient _client;

  String? get _uid => _client.auth.currentUser?.id;

  Future<Profile?> mine() async {
    final uid = _uid;
    if (uid == null) return null;
    final row = await _client.from('profiles').select().eq('id', uid).maybeSingle();
    if (row == null) return null;
    return Profile.fromMap(Map<String, dynamic>.from(row));
  }

  /// Usernames are stored lower-case; the database enforces it.
  Future<bool> isUsernameAvailable(String username) async {
    final value = username.trim().toLowerCase();
    if (value.length < 3) return false;
    final uid = _uid;
    final rows = await _client.from('profiles').select('id').eq('username', value).limit(1);
    return rows.isEmpty || rows.first['id'] == uid;
  }

  Future<void> saveProfile({
    required String username,
    required String displayName,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('لازم تسجل دخول الأول.');
    final value = username.trim().toLowerCase();
    final name = displayName.trim().isEmpty ? value : displayName.trim();
    await _client.from('profiles').upsert({
      'id': uid,
      'username': value,
      'display_name': name,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'id');
  }

  Future<String> uploadAvatar(Uint8List bytes, String extension) async {
    final uid = _uid;
    if (uid == null) throw StateError('لازم تسجل دخول الأول.');
    final path = '$uid/avatar/avatar.$extension';
    await _client.storage.from(AppConfig.coversBucket).uploadBinary(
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

  Future<String> avatarUrl(String path, {int seconds = 3600}) {
    return _client.storage.from(AppConfig.coversBucket).createSignedUrl(path, seconds);
  }

  Future<List<Profile>> search(String query) async {
    final value = query.trim();
    final uid = _uid;
    if (value.length < 2) return const [];
    final rows = await _client
        .from('profiles')
        .select()
        .or('username.ilike.%$value%,display_name.ilike.%$value%')
        .limit(20);
    return rows
        .map((row) => Profile.fromMap(Map<String, dynamic>.from(row)))
        .where((profile) => profile.id != uid)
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
