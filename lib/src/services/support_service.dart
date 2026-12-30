import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// What a person writes when something goes wrong.
///
/// The message goes into `support_messages` with the little that makes it
/// useful to read later — which device, which version, who — so nobody has to
/// ask «إنت على إيه؟» before they can help. The row is theirs: the table only
/// lets an owner insert and read their own rows.
class SupportService {
  SupportService(this._client);

  final SupabaseClient _client;

  /// A short, stable label for the build the person is running.
  static String get platformLabel {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.linux:
        return 'linux';
      default:
        return 'unknown';
    }
  }

  Future<void> send({
    required String kind,
    required String message,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('لازم تسجّل دخولك الأول.');
    }
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      throw StateError('اكتب المشكلة الأول.');
    }
    final name = (user.userMetadata?['display_name'] as String?)?.trim();
    final row = await _client
        .from('support_messages')
        .insert({
          'user_id': user.id,
          'name': (name == null || name.isEmpty) ? user.email : name,
          'email': user.email,
          'platform': platformLabel,
          'app_version': AppConfig.appVersion,
          'kind': kind,
          'message': trimmed.length > 4000 ? trimmed.substring(0, 4000) : trimmed,
        })
        .select('id')
        .single();
    // A note to Marwan's Telegram so a message does not sit unread. If the
    // note fails, the message is already saved: the person is not asked to
    // send it again.
    try {
      await _client.functions.invoke(
        'support-notify',
        body: {'id': row['id']},
      );
    } catch (_) {}
    return;
  }

  /// The person's own earlier messages, newest first.
  Future<List<Map<String, dynamic>>> mine({int limit = 20}) async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    final rows = await _client
        .from('support_messages')
        .select('id, kind, message, status, created_at')
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(limit);
    return (rows as List).cast<Map<String, dynamic>>();
  }
}
