import 'dart:convert';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// A link that opens one recording for whoever holds it.
class ShareLink {
  const ShareLink({
    required this.id,
    required this.token,
    required this.url,
    this.expiresAt,
    this.revokedAt,
    this.views = 0,
    this.allowDownload = false,
    this.allowReshare = false,
  });

  final String id;
  final String token;
  final String url;
  final DateTime? expiresAt;
  final DateTime? revokedAt;
  final int views;
  final bool allowDownload;
  final bool allowReshare;

  bool get isLive =>
      revokedAt == null && (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  factory ShareLink.fromMap(Map<String, dynamic> map) {
    final token = (map['token'] as String?) ?? '';
    return ShareLink(
      id: (map['id'] as String?) ?? '',
      token: token,
      url: publicUrlFor(token),
      expiresAt: DateTime.tryParse((map['expires_at'] as String?) ?? ''),
      revokedAt: DateTime.tryParse((map['revoked_at'] as String?) ?? ''),
      views: (map['views'] as num?)?.toInt() ?? 0,
      allowDownload: map['allow_download'] == true,
      allowReshare: map['allow_reshare'] == true,
    );
  }

  /// Where a link points. The page reads the token from its own path.
  static String publicUrlFor(String token) => '${AppConfig.releaseBaseUrl}/s/$token';

  /// A long random token: 32 characters of a URL-safe alphabet, from a
  /// cryptographic source. The link is the only thing protecting the
  /// recording, so it must not be guessable or predictable.
  static String newToken([Random? random]) {
    const alphabet =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final source = random ?? Random.secure();
    return List<String>.generate(
      32,
      (_) => alphabet[source.nextInt(alphabet.length)],
    ).join();
  }
}

/// Creating, listing and revoking share links. Only the owner can do any of
/// it; the public page reads through a function that keeps the bucket private.
class ShareLinkService {
  ShareLinkService(this._client);

  final SupabaseClient _client;

  static const int defaultDays = 7;

  String get _uid {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('لازم تسجل دخول الأول.');
    return user.id;
  }

  Future<List<ShareLink>> forRecording(String recordingId) async {
    final rows = await _client
        .from('share_links')
        .select()
        .eq('recording_id', recordingId)
        .order('created_at', ascending: false);
    return rows
        .map((row) => ShareLink.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Creates a link. Seven days by default; [days] of null means no expiry.
  Future<ShareLink> create({
    required String recordingId,
    int? days = defaultDays,
    bool allowDownload = false,
    bool allowReshare = false,
  }) async {
    final token = ShareLink.newToken();
    final expires = days == null ? null : DateTime.now().toUtc().add(Duration(days: days));
    final row = await _client
        .from('share_links')
        .insert({
          'recording_id': recordingId,
          'owner_id': _uid,
          'token': token,
          'allow_download': allowDownload,
          'allow_reshare': allowReshare,
          'expires_at': expires?.toIso8601String(),
        })
        .select()
        .single();
    return ShareLink.fromMap(Map<String, dynamic>.from(row));
  }

  /// Turns a link off for good. The page reports it as revoked from then on.
  Future<void> revoke(String linkId) async {
    await _client
        .from('share_links')
        .update({'revoked_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', linkId);
  }
}

/// The words that go with a link, kept separate so they can be checked.
class ShareLinkMessage {
  const ShareLinkMessage._();

  static String text({required String title, required String url, int? days}) {
    final clean = title.trim().isEmpty ? 'تسجيل' : title.trim();
    final lines = <String>['🎧 $clean', url];
    if (days != null) {
      lines.add(days == 1 ? 'اللينك شغال لمدة يوم.' : 'اللينك شغال لمدة $days أيام.');
    }
    return lines.join('\n');
  }

  /// The encoded WhatsApp share for the link.
  static String whatsappUrl(String text) =>
      'https://wa.me/?text=${Uri.encodeComponent(text)}';

  /// Kept for callers that only need the payload, e.g. clipboard copies.
  static String payload(String text) => jsonEncode({'text': text});
}
