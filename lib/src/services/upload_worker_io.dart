import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../config.dart';
import '../storage/upload_queue.dart';
import 'recordings_service.dart';
import 'upload_log.dart';

/// Finishes uploads that were still owed when the app left the screen.
///
/// A recording that is already on the device should not depend on the app being
/// open: Android runs this job in its own isolate, signs in with the session on
/// the device, and sends whatever the queue still holds. The screen can be
/// locked, the app can be closed, the phone can be in a pocket — the work goes
/// on, and a task that still fails stays in the queue with its code.
const String uploadTaskName = 'sada.upload.drain';
const String uploadUniqueName = 'sada-uploads';

@pragma('vm:entry-point')
void uploadDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      await UploadWorker.drainOnce();
    } catch (_) {
      // The queue is on disk: a job that cannot run costs time, not a recording.
    }
    return true;
  });
}

class UploadWorker {
  const UploadWorker._();

  /// Asked for whenever something enters the queue: one job, replaced by a
  /// newer request, so ten recordings do not become ten jobs.
  static Future<void> schedule() async {
    if (!Platform.isAndroid) return;
    if (!AppConfig.isConfigured) return;
    try {
      await Workmanager().initialize(uploadDispatcher);
      await Workmanager().registerOneOffTask(
        uploadUniqueName,
        uploadTaskName,
        existingWorkPolicy: ExistingWorkPolicy.replace,
        constraints: Constraints(networkType: NetworkType.connected),
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
    } catch (_) {
      // No background work on this device; the app still drains on open.
    }
  }

  static Future<void> cancel() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().cancelByUniqueName(uploadUniqueName);
    } catch (_) {}
  }

  static bool _initialized = false;

  static Future<SupabaseClient?> _client() async {
    try {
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

  /// One pass over the queue. Returns how many recordings reached the server.
  static Future<int> drainOnce() async {
    if (!AppConfig.isConfigured) return 0;
    final client = await _client();
    if (client == null) return 0;
    if (client.auth.currentUser == null) return 0;

    final queue = UploadQueue(onAttempt: (task) => UploadLog(client).record(task));
    final owed = await queue.outstanding();
    if (owed.isEmpty) return 0;

    final service = RecordingsService(client);
    var uploaded = 0;
    for (final task in owed) {
      if (task.attempts >= UploadQueue.maxAttempts) continue;
      final after = await queue.run(task, (current) async {
        final bytes = await _read(current.path);
        if (bytes.isEmpty) throw StateError('empty_file');
        final saved = await service.upload(
          bytes: bytes,
          title: current.title,
          originalFilename: current.originalFilename,
          mimeType: current.mimeType,
          description: current.description,
          durationSeconds: current.durationSeconds,
        );
        return saved.id;
      });
      if (after.state == UploadState.uploaded) {
        uploaded++;
        await queue.discardLocalFileIfSettled(after);
      }
    }
    return uploaded;
  }

  static Future<Uint8List> _read(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return Uint8List(0);
      return await file.readAsBytes();
    } catch (_) {
      return Uint8List(0);
    }
  }
}


/// The names the app calls, so the web and Android share one import.
Future<void> scheduleUploadDrain() => UploadWorker.schedule();

Future<void> cancelUploadDrain() => UploadWorker.cancel();

Future<int> drainUploadsOnce() => UploadWorker.drainOnce();
