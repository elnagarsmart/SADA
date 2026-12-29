import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../config.dart';
import '../platform/toast.dart';
import 'notifications.dart';
import 'notify_prefs.dart';

/// Checks for new shares while the app is closed, without Firebase.
///
/// Android runs a WorkManager job about every 15 minutes: it signs in with the
/// session already on the device, asks the server for shares newer than the
/// last one seen, and puts each one in the notification shade. That is the only
/// honest way to do this without a push service: the interval is a floor the
/// system can stretch (Doze, battery savers), and a share can arrive up to a
/// quarter of an hour late. Windows and macOS only notify while the app runs,
/// and iOS needs APNs, which is not set up.
const String sharePollTask = 'sada.share.poll';
const String sharePollUnique = 'sada-shares';
const String _lastSeenKey = 'sada_poll_last_seen';

/// Entry point the system calls in a fresh isolate. It must stay top-level and
/// annotated, or release builds strip it and the job silently does nothing.
@pragma('vm:entry-point')
void sharePollDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      await NotifyPrefs.load();
      await SharePoll.check();
    } catch (_) {
      // A failed check just means the next one tells them.
    }
    return true;
  });
}

class SharePoll {
  const SharePoll._();

  /// Asked once after sign-in. A refusal (older Android, restricted profile) is
  /// not an error: the app keeps its in-app notifications.
  static Future<void> schedule() async {
    // The web has no WorkManager, and asking Platform there throws.
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await Workmanager().initialize(sharePollDispatcher);
      await Workmanager().registerPeriodicTask(
        sharePollUnique,
        sharePollTask,
        frequency: const Duration(minutes: 15),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
      );
      // Proves the schedule is in place: if this notification never appears,
      // the phone is blocking notifications, not the background check.
      final prefs = await SharedPreferences.getInstance();
      final told = prefs.getBool('sada_poll_scheduled_notice') ?? false;
      if (!told) {
        await showToast(
          title: 'صدى بيشتغل في الخلفية',
          body: 'هنتحقق من المشاركات الجديدة كل ربع ساعة والتطبيق مقفول.',
        );
        await prefs.setBool('sada_poll_scheduled_notice', true);
      }
    } catch (_) {
      // No background checks on this device; everything else still works.
    }
  }

  static Future<void> cancel() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await Workmanager().cancelByUniqueName(sharePollUnique);
    } catch (_) {}
  }

  /// Marks everything up to now as already known, so opening the app does not
  /// turn into a second notification for shares that are on screen.
  static Future<void> touch() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastSeenKey, DateTime.now().toUtc().toIso8601String());
    } catch (_) {}
  }

  /// Runs in the background isolate: one pass over what is waiting for them.
  static Future<void> check() async {
    if (!NotifyPrefs.enabled || !AppConfig.isConfigured) return;
    final client = await _client();
    if (client == null) return;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;

    final prefs = await SharedPreferences.getInstance();
    final since = prefs.getString(_lastSeenKey);
    final rows = await client
        .from('recording_shares')
        .select('id, created_at, recording_id, shared_by_id, owner_id')
        .eq('recipient_id', uid)
        .inFilter('status', ['pending', 'active'])
        .gt('created_at', since ?? '1970-01-01T00:00:00Z')
        .order('created_at', ascending: true)
        .limit(10);

    var newest = since;
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw);
      final created = row['created_at'] as String?;
      if (created != null && (newest == null || created.compareTo(newest) > 0)) {
        newest = created;
      }
      final id = row['id'] as String?;
      if (id == null) continue;
      final notification = await _describe(client, row);
      await showToast(title: notification.title, body: notification.body);
    }
    if (newest != null) await prefs.setString(_lastSeenKey, newest);
  }

  static bool _initialized = false;

  static Future<SupabaseClient?> _client() async {
    try {
      // Inside the running app Supabase is already up: initialising it a second
      // time throws, and a check that quietly returned null would never show a
      // share that arrived while the app was closed.
      if (_initialized) return Supabase.instance.client;
      try {
        return Supabase.instance.client;
      } catch (_) {
        await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          anonKey: AppConfig.supabaseAnonKey,
        );
        _initialized = true;
        return Supabase.instance.client;
      }
    } catch (_) {
      return null;
    }
  }

  /// Runs when the app comes back to the front: anything that arrived while it
  /// was closed is announced once, and the cursor moves past it so the next
  /// check does not say it again.
  static Future<void> checkOnOpen() async {
    try {
      await check();
    } finally {
      await touch();
    }
  }

  /// The same words the in-app banner uses, so one share never reads two ways.
  static Future<AppNotification> _describe(
    SupabaseClient client,
    Map<String, dynamic> share,
  ) async {
    final ownerId = (share['shared_by_id'] ?? share['owner_id']) as String?;
    var who = 'حد';
    try {
      if (ownerId != null) {
        final profile = await client
            .from('profiles')
            .select('display_name, username')
            .eq('id', ownerId)
            .maybeSingle();
        final name = (profile?['display_name'] as String?)?.trim();
        final username = (profile?['username'] as String?)?.trim();
        if (name != null && name.isNotEmpty) {
          who = name;
        } else if (username != null && username.isNotEmpty) {
          who = username;
        }
      }
    } catch (_) {}
    String? title;
    try {
      final recordingId = share['recording_id'] as String?;
      if (recordingId != null) {
        final row = await client
            .from('recordings')
            .select('title')
            .eq('id', recordingId)
            .maybeSingle();
        title = (row?['title'] as String?)?.trim();
      }
    } catch (_) {}
    return shareNotification(
      id: share['id'] as String,
      sharer: who,
      title: title,
    );
  }
}
