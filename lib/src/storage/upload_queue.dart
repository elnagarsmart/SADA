import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// Where a recording is on its way to the server.
enum UploadState { pending, uploading, uploaded, failed }

/// One recording waiting to reach B2.
///
/// The file stays on the device until the server answers with its own bytes.
/// A recording that never arrived is not a recording, and deleting the local
/// copy before then is how a morning of recordings disappears.
class UploadTask {
  const UploadTask({
    required this.id,
    required this.path,
    required this.title,
    required this.originalFilename,
    required this.mimeType,
    required this.durationSeconds,
    required this.createdAt,
    this.description,
    this.state = UploadState.pending,
    this.attempts = 0,
    this.errorCode,
    this.recordingId,
  });

  final String id;
  final String path;
  final String title;
  final String originalFilename;
  final String mimeType;
  final int durationSeconds;
  final DateTime createdAt;
  final String? description;
  final UploadState state;
  final int attempts;

  /// The server's own word for what went wrong (`network`, `upload_failed`,
  /// `forbidden`, …). Shown to the person, not swallowed.
  final String? errorCode;

  /// The row id once the server has one.
  final String? recordingId;

  UploadTask copyWith({
    UploadState? state,
    int? attempts,
    String? errorCode,
    String? recordingId,
  }) =>
      UploadTask(
        id: id,
        path: path,
        title: title,
        originalFilename: originalFilename,
        mimeType: mimeType,
        durationSeconds: durationSeconds,
        createdAt: createdAt,
        description: description,
        state: state ?? this.state,
        attempts: attempts ?? this.attempts,
        errorCode: errorCode,
        recordingId: recordingId ?? this.recordingId,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'path': path,
        'title': title,
        'original_filename': originalFilename,
        'mime_type': mimeType,
        'duration_seconds': durationSeconds,
        'created_at': createdAt.toUtc().toIso8601String(),
        if (description != null) 'description': description,
        'state': state.name,
        'attempts': attempts,
        if (errorCode != null) 'error_code': errorCode,
        if (recordingId != null) 'recording_id': recordingId,
      };

  static UploadTask fromMap(Map<String, dynamic> map) => UploadTask(
        id: map['id'] as String,
        path: map['path'] as String,
        title: map['title'] as String? ?? 'تسجيل جديد',
        originalFilename: map['original_filename'] as String? ?? 'audio.m4a',
        mimeType: map['mime_type'] as String? ?? 'audio/mp4',
        durationSeconds: (map['duration_seconds'] as num?)?.toInt() ?? 0,
        createdAt:
            DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        description: map['description'] as String?,
        state: UploadState.values.firstWhere(
          (value) => value.name == map['state'],
          orElse: () => UploadState.pending,
        ),
        attempts: (map['attempts'] as num?)?.toInt() ?? 0,
        errorCode: map['error_code'] as String?,
        recordingId: map['recording_id'] as String?,
      );

  /// What the person is told. A failure carries the server's code so the
  /// reason is visible instead of a shrug.
  String get statusText => switch (state) {
        UploadState.pending => 'مستني الرفع',
        UploadState.uploading => 'بيترفع…',
        UploadState.uploaded => 'محفوظ على السيرفر',
        UploadState.failed => errorCode == null
            ? 'لسه ما اترفعش'
            : 'لسه ما اترفعش ($errorCode)',
      };

  bool get isSettled => state == UploadState.uploaded;
}

/// The queue of recordings that have not reached the server yet.
///
/// It lives in the device's own storage, so a closed app or a dead battery
/// leaves the work where it was: the recording is still on disk and the queue
/// still remembers it was owed.
class UploadQueue {
  UploadQueue({SharedPreferences? prefs}) : _prefsOverride = prefs;

  static const String _key = 'sada.upload_queue.v1';
  final SharedPreferences? _prefsOverride;

  Future<SharedPreferences> get _prefs async =>
      _prefsOverride ?? await SharedPreferences.getInstance();

  Future<List<UploadTask>> load() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return [
        for (final item in list)
          if (item is Map) UploadTask.fromMap(Map<String, dynamic>.from(item)),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<UploadTask> tasks) async {
    final prefs = await _prefs;
    await prefs.setString(_key, jsonEncode(tasks.map((task) => task.toMap()).toList()));
  }

  Future<UploadTask> add(UploadTask task) async {
    final tasks = await load();
    tasks.removeWhere((other) => other.id == task.id);
    tasks.add(task);
    await _save(tasks);
    return task;
  }

  Future<void> update(String id, UploadTask Function(UploadTask) change) async {
    final tasks = await load();
    final index = tasks.indexWhere((task) => task.id == id);
    if (index == -1) return;
    tasks[index] = change(tasks[index]);
    await _save(tasks);
  }

  Future<void> remove(String id) async {
    final tasks = await load();
    tasks.removeWhere((task) => task.id == id);
    await _save(tasks);
  }

  /// Everything still owed to the server, oldest first.
  Future<List<UploadTask>> outstanding() async {
    final tasks = await load();
    return tasks.where((task) => !task.isSettled).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  /// A recording that failed three times is not retried in the background any
  /// more; the person gets a button instead. It stays in the queue either way.
  static const int maxAttempts = 3;

  static Duration backoffFor(int attempt) =>
      Duration(seconds: attempt <= 1 ? 2 : (attempt == 2 ? 6 : 15));

  /// Runs one task to its end: upload, then a read-back the caller performs.
  /// Returns the task as it stands afterwards, whatever happened.
  Future<UploadTask> run(
    UploadTask task,
    Future<String> Function(UploadTask task) send,
  ) async {
    var current = task.copyWith(state: UploadState.uploading);
    await update(task.id, (_) => current);
    try {
      final recordingId = await send(current);
      current = current.copyWith(
        state: UploadState.uploaded,
        recordingId: recordingId,
        attempts: current.attempts + 1,
      );
      await update(task.id, (_) => current);
      return current;
    } catch (error) {
      final code = _codeOf(error);
      current = current.copyWith(
        state: UploadState.failed,
        attempts: current.attempts + 1,
        errorCode: code,
      );
      await update(task.id, (_) => current);
      return current;
    }
  }

  /// Drains everything owed, with a pause between attempts. A task that fails
  /// stays queued: nothing is thrown away because a network blinked.
  Future<List<UploadTask>> drain(
    Future<String> Function(UploadTask task) send, {
    int maxTasks = 10,
    void Function(UploadTask task)? onProgress,
  }) async {
    final pending = (await outstanding()).take(maxTasks).toList();
    final results = <UploadTask>[];
    for (final task in pending) {
      var current = task;
      while (current.attempts < maxAttempts) {
        current = await run(current, send);
        onProgress?.call(current);
        if (current.state == UploadState.uploaded) break;
        await Future<void>.delayed(backoffFor(current.attempts));
      }
      results.add(current);
    }
    return results;
  }

  static String _codeOf(Object error) {
    final text = error.toString();
    // StorageFailure prints as `StorageFailure(code)`: keep the code, which is
    // the part a person can act on.
    final match = RegExp(r'\(([a-z0-9_]+)').firstMatch(text);
    if (match != null) return match.group(1)!;
    return text.length > 40 ? text.substring(0, 40) : text;
  }

  /// Removes the local file behind a task that the server has confirmed, and
  /// only then. A file with work still owed stays where it is.
  Future<void> discardLocalFileIfSettled(UploadTask task) async {
    if (!task.isSettled) return;
    try {
      final file = File(task.path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // A file that will not delete is a nuisance, not a data loss.
    }
  }
}
