import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../storage/storage.dart';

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
    await Storage.covers(_client).upload(
          path,
          bytes,
          contentType: extension == 'png' ? 'image/png' : 'image/jpeg',
          upsert: true,
        );
    await _client.from('profiles').update({
      'avatar_path': path,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', uid);
    return path;
  }

  /// Three free handles close to the one he wanted, so a taken name is a
  /// choice instead of a dead end.
  Future<List<String>> suggestUsernames(String base) async {
    final clean = base.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '');
    final root = clean.isEmpty ? 'sada' : clean;
    final candidates = <String>[
      '$root${DateTime.now().year % 100}',
      '${root}_sada',
      '${root}1',
      '${root}_s',
      '${root}7',
      '${root}22',
    ];
    final free = <String>[];
    for (final candidate in candidates) {
      if (free.length >= 3) break;
      if (candidate.length < 3) continue;
      try {
        if (await isUsernameAvailable(candidate)) free.add(candidate);
      } catch (_) {
        // Skip a candidate we cannot check; the others still count.
      }
    }
    return free;
  }

  /// A ready-made picture instead of an upload; same column, a `preset:` value.
  Future<void> setPresetAvatar(int index) async {
    final uid = _uid;
    if (uid == null) throw StateError('لازم تسجل دخول الأول.');
    await _client.from('profiles').update({
      'avatar_path': 'preset:$index',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', uid);
  }

  Future<String> avatarUrl(String path, {int seconds = 3600}) {
    return Storage.covers(_client).signedUrl(path, seconds: seconds);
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
