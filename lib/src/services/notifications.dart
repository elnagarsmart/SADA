import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../platform/toast.dart';
import 'notify_prefs.dart';
import 'share_poll.dart';

/// One thing worth a person's attention, in words ready to show.
class AppNotification {
  const AppNotification({
    required this.title,
    required this.body,
    required this.key,
  });

  final String title;
  final String body;

  /// Stable identity, so the same share never notifies twice.
  final String key;
}

/// The words for a share that just arrived, in one place so every screen and
/// every future delivery channel says the same thing.
AppNotification shareNotification({
  required String id,
  String? sharer,
  String? title,
}) {
  final who = (sharer != null && sharer.trim().isNotEmpty) ? sharer.trim() : 'حد';
  final subject = (title != null && title.trim().isNotEmpty) ? '«${title.trim()}»' : 'تسجيل';
  return AppNotification(
    title: 'مشاركة جديدة',
    body: '$who شاركك $subject',
    key: id,
  );
}

/// Watches for shares that arrive for the signed-in person and turns them into
/// notifications. Realtime gives the instant path; anything that already sees a
/// new share calls [announce], because Realtime only fires once the table is
/// published to it.
///
/// This is the single place an in-app event becomes a notification. Adding
/// OS-level delivery (FCM, Windows toast) means handing the same
/// [AppNotification] to another sink here, not touching the screens.
class NotificationCenter {
  NotificationCenter(this._client);

  final SupabaseClient _client;

  final _controller = StreamController<AppNotification>.broadcast();
  final _seen = <String>{};
  RealtimeChannel? _channel;
  String? _uid;

  Stream<AppNotification> get stream => _controller.stream;

  /// Called after sign-in, and again when the same account opens the app.
  Future<void> start(String uid) async {
    if (_uid == uid && _channel != null) return;
    await stop();
    _uid = uid;
    _seen.clear();
    await _seedSeen(uid);
    _subscribe(uid);
    // While the app is closed, Android checks for shares itself; everything on
    // screen counts as seen so the same share is never announced twice.
    unawaited(SharePoll.touch());
    unawaited(SharePoll.schedule());
  }

  Future<void> stop() async {
    unawaited(SharePoll.cancel());
    final channel = _channel;
    _channel = null;
    _uid = null;
    if (channel != null) {
      try {
        await _client.removeChannel(channel);
      } catch (_) {
        // A dead socket is not a reason to break sign-out.
      }
    }
  }

  void dispose() {
    stop();
    _controller.close();
  }

  /// Anything already waiting when the app opens is not news; it is on screen.
  Future<void> _seedSeen(String uid) async {
    try {
      final rows = await _client
          .from('recording_shares')
          .select('id')
          .eq('recipient_id', uid)
          .inFilter('status', ['pending', 'active']);
      for (final row in rows) {
        _seen.add(Map<String, dynamic>.from(row)['id'] as String);
      }
    } catch (_) {
      // Offline: whatever lands later is announced when it is first seen.
    }
  }

  void _subscribe(String uid) {
    try {
      final channel = _client.channel('sada-shares:$uid');
      channel.onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'recording_shares',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'recipient_id',
          value: uid,
        ),
        callback: (payload) {
          final row = Map<String, dynamic>.from(payload.newRecord);
          _announce(row);
        },
      );
      channel.subscribe();
      _channel = channel;
    } catch (_) {
      // Realtime off or blocked: the screen's own refresh still announces it.
    }
  }

  /// Hands an already-built notification to the person. Anything that already
  /// sees a new share calls this, and the same key never shows twice.
  void announce(AppNotification notification) {
    if (!_seen.add(notification.key)) return;
    if (!NotifyPrefs.enabled) return;
    if (!_controller.isClosed) _controller.add(notification);
    unawaited(showToast(title: notification.title, body: notification.body));
  }

  void _announce(Map<String, dynamic> share) {
    final id = share['id'] as String?;
    if (id == null || !_seen.add(id)) return;
    if (!NotifyPrefs.enabled) return;
    unawaited(_describe(share).then((notification) {
      if (!_controller.isClosed) _controller.add(notification);
      unawaited(showToast(title: notification.title, body: notification.body));
    }));
  }

  Future<AppNotification> _describe(Map<String, dynamic> share) async {
    final ownerId = (share['shared_by_id'] ?? share['owner_id']) as String?;
    final recordingId = share['recording_id'] as String?;
    var who = 'حد';
    try {
      if (ownerId != null) {
        final profile = await _client
            .from('profiles')
            .select('display_name, username')
            .eq('id', ownerId)
            .maybeSingle();
        final name = profile?['display_name'] as String?;
        final username = profile?['username'] as String?;
        who = (name != null && name.trim().isNotEmpty)
            ? name.trim()
            : (username ?? who);
      }
    } catch (_) {
      // A hidden profile is not a reason to stay silent.
    }
    String? title;
    try {
      if (recordingId != null) {
        final row = await _client
            .from('recordings')
            .select('title')
            .eq('id', recordingId)
            .maybeSingle();
        title = (row?['title'] as String?)?.trim();
      }
    } catch (_) {
      // A pending share hides its recording until it is accepted.
    }
    return shareNotification(
      id: share['id'] as String,
      sharer: who,
      title: title,
    );
  }
}
