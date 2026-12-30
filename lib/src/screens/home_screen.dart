import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app.dart';
import '../audio_settings.dart';
import '../models.dart';
import '../services/listen_later.dart';
import '../services/playback_queue.dart';
import '../platform/bytes.dart';
import '../platform/incoming_audio.dart';
import '../storage/audio_length.dart';
import '../storage/audio_probe.dart';
import '../storage/zip_writer.dart';
import '../services/upload_log.dart';
import '../services/upload_worker.dart';
import '../storage/upload_queue.dart';
import '../theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/avatar.dart';
import '../widgets/background.dart';
import '../widgets/glass.dart';
import '../widgets/share_sheet.dart';
import '../widgets/ios_hint.dart';
import '../widgets/motion.dart';
import '../widgets/page_body.dart';
import '../widgets/sada_page_route.dart';
import 'friends_screen.dart';
import 'groups_screen.dart';
import 'profile_screen.dart';
import 'recording_detail_screen.dart';
import 'restore_screen.dart';
import 'help_screen.dart';
import 'shared_screen.dart';
import '../errors.dart';
import '../open_link.dart';
import '../services/notifications.dart';
import '../services/share_poll.dart';
import '../services/offline_cache.dart';
import '../services/update_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.profile});

  final Profile profile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final AudioRecorder _recorder = AudioRecorder();

  /// A slow ring behind the mic button while it is recording.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late Profile _profile = widget.profile;
  final List<Recording> _mine = [];
  final List<Recording> _incoming = [];
  Timer? _timer;
  Duration _elapsed = Duration.zero;
  /// Recordings whose row exists but whose audio never reached storage.
  final Set<String> _missingAudio = {};
  /// Recordings the server has not confirmed yet, oldest first.
  late final UploadQueue _queue = UploadQueue(onAttempt: _recordAttempt);
  List<UploadTask> _owed = const [];

  /// Live microphone levels, one per bar, newest last. Silence sits near zero.
  StreamSubscription<Amplitude>? _ampSub;
  List<double> _levels = List<double>.filled(44, 0.05);
  bool _isRecording = false;

  /// Recording can stop and carry on: the recorder keeps writing one file, and
  /// the clock only runs while the mic is actually open.
  bool _paused = false;

  /// Selecting several recordings to share at once. A long press starts it, so
  /// nothing about the list changes for someone who only wants to play one.
  bool _selecting = false;
  final Set<String> _selected = <String>{};
  bool _ampSeen = false;
  Timer? _ampFallback;
  bool _busy = false;
  String? _busyProgress;
  bool _loading = true;
  String? _error;
  UpdateInfo? _update;
  Timer? _dailyCheck;
  Timer? _sharePoll;
  StreamSubscription<AppNotification>? _notifications;
  Timer? _noticeTimer;
  SadaServices? _services;
  String _query = '';
  bool _onlyLater = false;
  _SortMode _sort = _SortMode.newest;
  bool _offline = false;
  int _friendRequests = 0;

  /// What the list shows: his recordings filtered by the search box, in the
  /// order he picked.
  List<Recording> get _visibleMine {
    final term = _query.trim().toLowerCase();
    final list = _mine.where((recording) {
      if (_onlyLater && !ListenLater.instance.contains(recording.id)) return false;
      if (term.isEmpty) return true;
      return recording.title.toLowerCase().contains(term) ||
          (recording.description ?? '').toLowerCase().contains(term);
    }).toList();
    switch (_sort) {
      case _SortMode.newest:
        list.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
      case _SortMode.oldest:
        list.sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));
      case _SortMode.longest:
        list.sort((a, b) => (b.durationSeconds ?? 0).compareTo(a.durationSeconds ?? 0));
      case _SortMode.shortest:
        list.sort((a, b) => (a.durationSeconds ?? 0).compareTo(b.durationSeconds ?? 0));
      case _SortMode.title:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    // «اسمعلها بعدين» lives on the device, so the filter is ready before the
    // first network call returns.
    ListenLater.instance.load().then((_) {
      if (mounted) setState(() {});
    });
    ListenLater.instance.addListener(_onListenLaterChanged);
    _checkUpdate();
    // Once a day, not in a loop: a version check on launch and then daily.
    _dailyCheck = Timer.periodic(const Duration(days: 1), (_) => _checkUpdate());
    // Shares can land while he is looking at the list; check quietly so a new
    // one shows up without him refreshing the screen.
    _sharePoll = Timer.periodic(const Duration(seconds: 40), (_) => _pollShares());
    // Audio shared into SADA from another app lands here: the save dialog opens
    // with the file's own name, and the file goes through the same upload as a
    // recording made in the app.
    listenForIncomingAudio(_acceptIncoming);
    unawaited(_takeIncomingOnOpen());
    // Shares that land while the app is open arrive as notifications: Realtime
    // when it is on, the poll below as the safety net.
    final services = SadaScope.of(context);
    _services = services;
    _notifications = services.notifications.stream.listen(_onNotification);
    final uid = services.uid;
    if (uid != null) {
      unawaited(services.notifications.start(uid));
    }
    _refresh();
    // Anything the server has not confirmed yet is tried again on open, so a
    // closed app or a dead battery costs time, not the recording.
    unawaited(_drainQueue());
    // A link can open a screen directly: `?screen=restore` lands on the server
    // check, which is what a person needs after a reinstall.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final screen = Uri.base.queryParameters['screen'];
      if (screen == 'restore') {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const RestoreScreen()),
        );
      }
      // `?screen=help` opens the help box, so a person who was told «ابعتلنا
      // من هنا» lands on it instead of hunting through the profile.
      if (screen == 'help') {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const HelpScreen()),
        );
      }
    });
    // Coming back from the background is the one moment a share can have
    // landed without the app hearing about it: one check runs here, then the
    // list is refreshed so what was announced is also on screen.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(SharePoll.checkOnOpen());
      _refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulse.dispose();
    _notifications?.cancel();
    _noticeTimer?.cancel();
    _services?.notifications.stop();
    _dailyCheck?.cancel();
    _sharePoll?.cancel();
    ListenLater.instance.removeListener(_onListenLaterChanged);
    _ampSub?.cancel();
    _timer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  /// [quiet] keeps what is on screen while the lists reload, for the return
  /// from a screen: the spinner there made every step back feel slow.
  Future<void> _refresh({bool quiet = false}) async {
    if (!mounted) return;
    if (!quiet) setState(() => _loading = true);
    final services = SadaScope.of(context);
    try {
      final results = await Future.wait([
        services.recordings.listMine(),
        services.recordings.listSharedWithMe(),
        services.profiles.mine(),
      ]);
      final mine = results[0] as List<Recording>;
      final incoming = results[1] as List<Recording>;
      final profile = results[2] as Profile?;
      unawaited(_loadFriendRequests());
      final uid = services.uid;
      if (uid != null) {
        // Best effort: a device that cannot write the cache still shows the list.
        try {
          await services.offline.save(uid, mine, incoming);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        if (profile != null) _profile = profile;
        _mine
          ..clear()
          ..addAll(mine);
        _incoming
          ..clear()
          ..addAll(incoming);
        _error = null;
        _offline = false;
      });
      unawaited(_probeMissingAudio(mine));
    } catch (error) {
      // No connection: show the last list this device loaded instead of an
      // error screen, and say plainly that it is a saved copy.
      CachedList? cached;
      final uid = services.uid;
      if (uid != null) {
        try {
          cached = await services.offline.load(uid);
        } catch (_) {
          cached = null;
        }
      }
      if (!mounted) return;
      final cachedMine = cached?.mine;
      final cachedIncoming = cached?.incoming;
      if (cachedMine != null && cachedIncoming != null) {
        setState(() {
          _mine
            ..clear()
            ..addAll(cachedMine);
          _incoming
            ..clear()
            ..addAll(cachedIncoming);
          _offline = true;
          _error = null;
        });
      } else {
        setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل تسجيلاتك دلوقتي.'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// A row can outlive its file. Only rows with no duration are worth asking
  /// about, so an ordinary list costs no extra request, and a probe that fails
  /// leaves the row alone: silence is not a verdict that the audio is gone.
  Future<void> _probeMissingAudio(List<Recording> mine) async {
    final candidates = mine
        .where((r) => r.isMine && !r.isPendingShare && (r.durationSeconds ?? 0) == 0)
        .toList();
    if (candidates.isEmpty) return;
    final services = SadaScope.of(context);
    for (final recording in candidates) {
      if (!mounted) return;
      if (_missingAudio.contains(recording.id)) continue;
      try {
        final url = await services.recordings.playUrl(recording);
        if (await audioMissingAt(url)) {
          if (!mounted) return;
          setState(() => _missingAudio.add(recording.id));
        }
      } catch (_) {
        // Leave it: a failed probe is not proof that the audio is missing.
      }
    }
  }

  /// Everything that should reach him as a notification lands here.
  void _onNotification(AppNotification notification) {
    if (!mounted) return;
    // A banner at the top of the body: a bar pinned to the window's bottom edge
    // gets clipped, and a share is worth more than a cropped sentence.
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearMaterialBanners();
    messenger.showMaterialBanner(MaterialBanner(
      backgroundColor: SadaColors.surface,
      leading: Icon(Icons.notifications_active_outlined, color: SadaColors.accent),
      content: Text(
        '${notification.title}: ${notification.body}',
        style: TextStyle(color: SadaColors.text),
      ),
      actions: [
        TextButton(
          onPressed: messenger.clearMaterialBanners,
          child: const Text('تمام'),
        ),
      ],
    ));
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 8), messenger.clearMaterialBanners);
    unawaited(_pollShares());
  }

  Future<void> _pollShares() async {
    if (!mounted || _loading || _isRecording) return;
    try {
      final services = SadaScope.of(context);
      final incoming = await services.recordings.listSharedWithMe();
      if (!mounted) return;
      final known = _incoming.map((recording) => recording.id).toSet();
      final fresh = incoming.where((recording) => !known.contains(recording.id)).toList();
      if (fresh.isEmpty) return;
      setState(() {
        _incoming
          ..clear()
          ..addAll(incoming);
      });
      final first = fresh.first;
      services.notifications.announce(
        fresh.length > 1
            ? AppNotification(
                title: 'مشاركة جديدة',
                body: 'وصلك ${fresh.length} تسجيلات جديدة',
                key: 'batch:${first.shareId ?? first.id}',
              )
            : AppNotification(
                title: 'مشاركة جديدة',
                body: 'وصلك ${first.title}',
                key: first.shareId ?? first.id,
              ),
      );
    } catch (_) {
      // A quiet background check: if it fails, the next one tries again.
    }
  }

  Future<void> _takeIncomingOnOpen() async {
    final files = await takeIncomingAudio();
    if (files.isNotEmpty && mounted) await _acceptIncoming(files);
  }

  /// One dialog for the whole batch: a share of five files is one decision, not
  /// five dialogs. The first file's name is the suggestion, and every file is
  /// saved as «الاسم» or «الاسم ٢» when there are several.
  Future<void> _acceptIncoming(List<IncomingAudio> files) async {
    if (files.isEmpty || !mounted) return;
    final draft = await _askRecordingMeta(suggestedName: files.first.suggestedTitle);
    if (draft == null) return;
    for (var index = 0; index < files.length; index++) {
      final file = files[index];
      final title = files.length == 1
          ? draft.title
          : '${draft.title.isEmpty ? file.suggestedTitle : draft.title} ${index + 1}';
      final seconds = await _durationOf(file.path);
      await _upload(file.path, duration: seconds.toDouble(), meta: draft.meta, title: title);
    }
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        _showMessage('محتاجين إذن المايك. افتح إعدادات الجهاز واسمح لصدى يستخدمه.');
        return;
      }
      var path = '';
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        path = '${dir.path}/sada_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }
      await _recorder.start(AudioSettings.recordConfig, path: path);
      _timer?.cancel();
      setState(() {
        _isRecording = true;
        _paused = false;
        _elapsed = Duration.zero;
        _error = null;
      });
      _startClock();
      _pulse.repeat();
      _listenToLevels();
    } catch (error) {
      _showMessage(sadaErrorText(error, 'مش قادرين نبدأ التسجيل.'));
    }
  }

  void _startClock() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _paused) return;
      setState(() => _elapsed += const Duration(seconds: 1));
    });
  }

  /// Stops and carries on inside the same file: the recorder pauses the stream,
  /// the clock stops with it, and nothing is re-encoded or split in two.
  Future<void> _togglePause() async {
    if (!_isRecording) return;
    try {
      if (_paused) {
        await _recorder.resume();
        if (!mounted) return;
        setState(() => _paused = false);
        _pulse.repeat();
        _listenToLevels();
      } else {
        await _recorder.pause();
        _timer?.cancel();
        _ampSub?.cancel();
        _ampFallback?.cancel();
        _pulse.stop();
        _pulse.value = 0;
        if (!mounted) return;
        setState(() {
          _paused = true;
          _levels = List<double>.filled(44, 0.05);
        });
      }
    } catch (error) {
      _showMessage(sadaErrorText(error, 'مش قادرين نوقف التسجيل مؤقتًا.'));
    }
  }

  /// Amplitude is in dBFS, roughly -50 (silence) to 0 (loud). Some browsers and
  /// devices never emit the stream, which left the bars frozen at rest; when
  /// nothing arrives the same numbers are polled instead, so the waveform is
  /// always the real microphone level.
  void _listenToLevels() {
    _ampSub?.cancel();
    _ampFallback?.cancel();
    _ampSeen = false;
    setState(() => _levels = List<double>.filled(44, 0.05));
    try {
      _ampSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 90))
          .listen((amp) {
        _ampSeen = true;
        _pushLevel(amp.current);
      });
    } catch (_) {
      _ampSub = null;
    }
    _ampFallback = Timer(const Duration(milliseconds: 1400), () {
      if (_ampSeen || !_isRecording || _paused) return;
      _pollLevels();
    });
  }

  void _pollLevels() {
    _ampFallback?.cancel();
    _ampFallback = Timer.periodic(const Duration(milliseconds: 140), (timer) async {
      if (!mounted || !_isRecording || _paused) {
        timer.cancel();
        return;
      }
      try {
        final amp = await _recorder.getAmplitude();
        _pushLevel(amp.current);
      } catch (_) {
        timer.cancel();
      }
    });
  }

  void _pushLevel(double decibels) {
    if (!mounted) return;
    final level = ((decibels + 48) / 48).clamp(0.0, 1.0);
    setState(() {
      _levels = [..._levels.skip(1), level];
    });
  }

  Future<void> _stopRecording() async {
    _ampSub?.cancel();
    _ampSub = null;
    _ampFallback?.cancel();
    _ampFallback = null;
    _pulse.stop();
    _pulse.value = 0;
    _timer?.cancel();
    setState(() {
      _isRecording = false;
      _paused = false;
      _levels = List<double>.filled(44, 0.05);
    });
    try {
      if (_paused) {
        try {
          await _recorder.resume();
        } catch (_) {}
      }
      final path = await _recorder.stop();
      if (path == null || path.isEmpty) {
        _showMessage('مفيش تسجيل اتحفظ.');
        return;
      }
      // The file's own length, not the timer: the timer counts how long the
      // screen was recording, and a stopwatch is not the audio.
      final fromFile = await _durationOf(path);
      final seconds = fromFile > 0 ? fromFile.toDouble() : _elapsed.inMilliseconds / 1000;
      final draft = await _askRecordingMeta();
      await _upload(
        path,
        duration: seconds,
        meta: draft?.meta,
        title: draft?.title,
      );
    } catch (error) {
      _showMessage(sadaErrorText(error, 'مش قادرين نوقف التسجيل.'));
    }
  }

  /// The recording's own name first, then the three facts he asked for: who
  /// collected it, who reads it, and when. Skipping is a tap away, and the name
  /// starts as a suggestion built from the collector so it is never the date.
  Future<({String title, RecordingMeta meta})?> _askRecordingMeta({String? suggestedName}) async {
    final fallback = (suggestedName ?? '').trim();
    final suggested = fallback.isEmpty ? 'تسجيل ${_stamp()}' : fallback;
    final title = TextEditingController(text: suggested);
    final collector = TextEditingController();
    final reader = TextEditingController();
    final now = DateTime.now();
    final date = TextEditingController(
        text: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}');
    var titleEdited = false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          // The keyboard on a small phone must not push «حفظ» off the screen.
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          title: const Text('اسم التسجيل وبياناته'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  autofocus: true,
                  onChanged: (_) => titleEdited = true,
                  decoration: const InputDecoration(labelText: 'اسم التسجيل'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: collector,
                  onChanged: (value) {
                    // Until he types a name himself, the collector names it:
                    // «تسجيل مروان» reads better than «تسجيل 28-12 14:05».
                    if (titleEdited) return;
                    final who = value.trim();
                    title.text = who.isEmpty ? suggested : 'تسجيل $who';
                    setDialogState(() {});
                  },
                  decoration: const InputDecoration(labelText: 'اسم الجامع'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reader,
                  decoration: const InputDecoration(labelText: 'اسم القارئ'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: date,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'التاريخ (سنة-شهر-يوم)'),
                ),
                const SizedBox(height: 8),
                Text('تقدر تسيب الباقي فاضي وتكتبه بعدين.',
                    style: SadaText.style(size: 11.5, color: SadaColors.muted, height: 1.6)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('تخطي'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return null;
    return (
      title: title.text.trim(),
      meta: RecordingMeta(
        collector: collector.text,
        reader: reader.text,
        recordedOn: date.text,
      ),
    );
  }

  Future<void> _upload(String path,
      {required double duration, RecordingMeta? meta, String? title}) async {
    setState(() => _busy = true);
    try {
      final bytes = await readFileBytes(path);
      if (bytes.isEmpty) {
        _showMessage('الملف فاضي، جرب تسجل تاني.');
        return;
      }
      final mime = AudioSettings.mimeType;
      final extension = AudioSettings.fileExtension;
      // The file's own length wins over the timer: an import or a paused
      // recording has no honest stopwatch behind it.
      final fromHeader = m4aDurationSeconds(bytes);
      final task = UploadTask(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        path: path,
        title: (title ?? '').trim().isEmpty ? 'تسجيل ${_stamp()}' : title!.trim(),
        originalFilename: 'sada_${DateTime.now().millisecondsSinceEpoch}.$extension',
        mimeType: mime,
        durationSeconds: fromHeader ?? duration.round(),
        sizeBytes: bytes.length,
        description: (meta ?? const RecordingMeta()).encode(null),
        createdAt: DateTime.now(),
      );
      // The file stays where it is until the server answers with its own bytes:
      // a save that has not arrived is not a save.
      await _queue.add(task);
      // Android finishes it even if the screen goes dark or the app is closed.
      unawaited(scheduleUploadDrain());
      final after = await _queue.run(task, _sendQueued);
      await _loadOwed();
      if (after.state == UploadState.uploaded) {
        await _queue.discardLocalFileIfSettled(after);
        _showMessage('التسجيل اتحفظ في حسابك.');
        try {
          final services = SadaScope.of(context);
          final reached =
              await services.groups.shareToGroups(after.recordingId ?? '');
          if (reached > 0) _showMessage('اتبعت لـ $reached من مجموعاتك.');
        } catch (_) {
          // The recording is saved either way; a failed group send is not fatal.
        }
      } else {
        _showMessage('التسجيل محفوظ على جهازك، ${after.statusText}.');
      }
      await _refresh();
    } catch (error) {
      _showMessage(_readable(error, 'مش قادرين نرفع التسجيل'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recordAttempt(UploadTask task) async {
    try {
      await UploadLog(SadaScope.of(context).client).record(task);
    } catch (_) {
      // The queue's own log already has the line.
    }
  }

  /// Sends one queued recording and returns the row id the server gave it.
  Future<String> _sendQueued(UploadTask task) async {
    final services = SadaScope.of(context);
    final bytes = await readFileBytes(task.path);
    if (bytes.isEmpty) {
      throw StateError('empty_file');
    }
    final saved = await services.recordings.upload(
      bytes: bytes,
      title: task.title,
      originalFilename: task.originalFilename,
      mimeType: task.mimeType,
      description: task.description,
      durationSeconds: task.durationSeconds,
    );
    return saved.id;
  }

  Future<void> _loadOwed() async {
    final owed = await _queue.outstanding();
    if (!mounted) return;
    setState(() => _owed = owed);
  }

  /// Tries everything still owed once more, with the queue's own pauses.
  Future<void> _drainQueue() async {
    await _loadOwed();
    if (_owed.isEmpty) return;
    final owed = _owed.where((task) => task.attempts < UploadQueue.maxAttempts).toList();
    if (owed.isEmpty) return;
    try {
      final results = await _queue.drain(_sendQueued, maxTasks: 5);
      for (final task in results) {
        await _queue.discardLocalFileIfSettled(task);
      }
    } catch (_) {
      // A drain that cannot run is not a lost recording: the queue keeps it.
    }
    await _loadOwed();
    if (mounted) await _refresh(quiet: true);
  }

  Future<void> _retryOwed() async {
    final owed = await _queue.outstanding();
    for (final task in owed) {
      await _queue.update(task.id, (old) => old.copyWith(attempts: 0, state: UploadState.pending));
    }
    await _drainQueue();
  }

  /// How long the file really is, read from the file. An import or a file
  /// shared in from another app used to be saved with a duration of zero, so it
  /// showed 00:00 and looked empty even when the audio was fine.
  Future<int> _durationOf(String? path) async {
    if (path == null || path.isEmpty) return 0;
    final player = AudioPlayer();
    try {
      await player.setSourceDeviceFile(path);
      final total = await player.getDuration();
      return ((total?.inMilliseconds ?? 0) / 1000).round();
    } catch (_) {
      try {
        await player.setSourceUrl(path);
        final total = await player.getDuration();
        return ((total?.inMilliseconds ?? 0) / 1000).round();
      } catch (_) {
        return 0;
      }
    } finally {
      try {
        await player.dispose();
      } catch (_) {}
    }
  }

  Future<void> _import() async {
    try {
      // Several files at once: a phone recording session is rarely one file.
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: true,
        withData: kIsWeb,
      );
      if (result == null || result.files.isEmpty) return;
      setState(() => _busy = true);
      final services = SadaScope.of(context);
      var added = 0;
      var failed = 0;
      for (final picked in result.files) {
        Uint8List? bytes = picked.bytes;
        if (bytes == null && picked.path != null) {
          bytes = await readFileBytes(picked.path!);
        }
        if (bytes == null || bytes.isEmpty) {
          failed++;
          continue;
        }
        final name = picked.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
        final seconds = await _durationOf(picked.path);
        try {
          await services.recordings.upload(
            bytes: bytes,
            title: name.isEmpty ? 'ملف صوتي' : name,
            originalFilename: picked.name,
            mimeType: picked.extension == null ? 'audio/mpeg' : 'audio/${picked.extension}',
            durationSeconds: seconds,
          );
          added++;
        } catch (_) {
          failed++;
        }
      }
      _showMessage(failed == 0
          ? (added == 1 ? 'الملف اتضاف لتسجيلاتك.' : 'اتضاف $added ملفات لتسجيلاتك.')
          : (added == 0
              ? 'الملفات ماتضافتش. جرّب تاني.'
              : 'اتضاف $added وفشل $failed. جرّب اللي فشل تاني.'));
      await _refresh();
    } catch (error) {
      _showMessage(_readable(error, 'مش قادرين نستورد الملف'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _readable(Object error, String fallback) => sadaErrorText(error, fallback);

  String _stamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(now.day)}/${two(now.month)} ${two(now.hour)}:${two(now.minute)}';
  }

  void _showMessage(String value) {
    if (!mounted) return;
    // Floating and lifted off the edge: a bar pinned to the very bottom gets
    // clipped by the window and reads as cut off.
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(value),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      duration: const Duration(seconds: 6),
    ));
  }

  Future<void> _open(Recording recording, {bool autoPlay = false}) async {
    await Navigator.of(context).push(
      SadaPageRoute(
        builder: (_) => RecordingDetailScreen(
          recording: recording,
          autoPlay: autoPlay,
        ),
      ),
    );
    await _refresh();
  }

  /// «شغّل الكل»: the list becomes a queue and the first recording starts.
  /// Everything after it follows on its own, so a lesson split into parts
  /// plays through without a tap between each one.
  Future<void> _playAll(List<Recording> items) async {
    final playable = items.where((r) => !_missingAudio.contains(r.id)).toList();
    if (playable.isEmpty) {
      _showMessage('مفيش تسجيلات صوتها موجود تشتغل.');
      return;
    }
    PlaybackQueue.instance.start(playable);
    await _open(playable.first, autoPlay: true);
    PlaybackQueue.instance.clear();
  }

  /// «تنزيل الكل»: one file instead of one download per recording. A recording
  /// whose audio cannot be read is counted and named at the end instead of
  /// silently missing from the archive.
  Future<void> _downloadAll(List<Recording> items) async {
    if (!supportsFileDownload) {
      _showMessage('التنزيل المباشر متاح في تطبيقات الجوال والكمبيوتر.');
      return;
    }
    if (items.isEmpty) return;
    final services = SadaScope.of(context);
    setState(() => _busy = true);
    final zip = ZipWriter();
    var failed = 0;
    try {
      for (var i = 0; i < items.length; i++) {
        final recording = items[i];
        if (mounted) {
          setState(() => _busyProgress = 'بنجهّز ${i + 1} من ${items.length}…');
        }
        try {
          final url = await services.recordings.downloadUrl(recording);
          final bytes = await readFileBytes(url);
          final dot = recording.storagePath.lastIndexOf('.');
          final extension =
              dot >= 0 ? recording.storagePath.substring(dot + 1) : 'm4a';
          zip.addFile('${_archiveName(recording.title)}.$extension', bytes);
        } catch (_) {
          failed++;
        }
      }
      if (zip.entryCount == 0) {
        _showMessage('مفيش تسجيل قدرنا نقرا صوته.');
        return;
      }
      final stamp = DateTime.now();
      final path = await saveDownload(
        zip.build(),
        'sada-${stamp.year}-${stamp.month.toString().padLeft(2, '0')}-${stamp.day.toString().padLeft(2, '0')}.zip',
      );
      _showMessage(failed == 0
          ? 'الملف اتحفظ في: $path'
          : 'الملف اتحفظ في: $path — $failed تسجيل صوتهم مش موجود.');
    } catch (error) {
      _showMessage(sadaErrorText(error, 'مش قادرين نجهّز الملف'));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyProgress = null;
        });
      }
    }
  }

  /// A file name a phone, a PC and a mac all accept: the recording's own name
  /// with the characters those systems refuse taken out.
  String _archiveName(String title) {
    final cleaned = title
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? 'تسجيل' : cleaned;
  }

  /// The update card shows only for a version newer than this build, and only
  /// until he closes it: the version he closed stays closed on this device.
  Future<void> _checkUpdate() async {
    final available = await UpdateService.available();
    if (available == null) {
      if (mounted) setState(() => _update = null);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getString(_updateDismissedKey) ?? '';
    if (!mounted) return;
    setState(() => _update = dismissed == available.version ? null : available);
  }

  static const String _updateDismissedKey = 'update_dismissed_version';

  Future<void> _dismissUpdate(UpdateInfo update) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_updateDismissedKey, update.version);
    if (mounted) setState(() => _update = null);
  }

  Widget _updateBanner(UpdateInfo update) {
    final target = updateTargetFor(
      update,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 6, 18, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SadaColors.accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.system_update_alt_rounded, size: 18, color: SadaColors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text('تحديث متاح — الإصدار ${update.version}',
                    style: SadaText.style(size: 14, weight: 600)),
              ),
              IconButton(
                tooltip: 'إخفاء',
                visualDensity: VisualDensity.compact,
                onPressed: () => _dismissUpdate(update),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          if (update.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(update.notes, style: SadaText.style(size: 12, color: SadaColors.muted)),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: () => openUpdateLink(target.url, reloadInstead: target.reload),
              child: Text(target.label),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final record = _recordPanel();
    final rawSections = <Widget>[
      const IosInstallHint(),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Text(_error!, style: SadaText.style(size: 12.5, color: SadaColors.danger)),
        ),
      if (_incoming.isNotEmpty) _incomingSection(),
      _mineSection(),
    ];
    final sections = <Widget>[
      for (var i = 0; i < rawSections.length; i++)
        Reveal(index: i, child: rawSections[i]),
    ];
    return Scaffold(
      bottomNavigationBar: _selecting ? _selectionBar() : null,
      body: SadaBackground(
        child: SafeArea(
          child: PageBody(
            maxWidth: 1100,
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  _wordmark(),
                  _header(),
                  _quickNav(),
                  if (_update != null) _updateBanner(_update!),
                  if (wide)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 380, child: record),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: sections,
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    record,
                    ...sections,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Friend requests waiting for an answer, so the friends button says so
  /// without him opening the screen to look.
  Future<void> _loadFriendRequests() async {
    try {
      final services = SadaScope.of(context);
      final entries = await services.friends.load();
      if (!mounted) return;
      final waiting = entries.where((e) => e.incoming && e.isPending).length;
      if (waiting != _friendRequests) setState(() => _friendRequests = waiting);
    } catch (_) {
      // A quiet count: the friends screen reports its own errors.
    }
  }

  Future<void> _openScreen(Widget screen) async {
    await Navigator.of(context).push(SadaPageRoute(builder: (_) => screen));
    if (!mounted) return;
    await _refresh(quiet: true);
  }

  /// The three places a person needs that are not on this list. Named in words,
  /// not left behind a bare icon in the corner.
  Widget _quickNav() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 2),
      child: Row(
        children: [
          Expanded(
            child: _navTile(
              icon: Icons.people_alt_rounded,
              label: 'الأصدقاء',
              badge: _friendRequests,
              onTap: () => _openScreen(const FriendsScreen()),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _navTile(
              icon: Icons.groups_rounded,
              label: 'المجموعات',
              badge: 0,
              onTap: () => _openScreen(const GroupsScreen()),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _navTile(
              icon: Icons.inbox_rounded,
              label: 'وارد المشاركات',
              badge: _incoming.length,
              onTap: () => _openScreen(const SharedScreen()),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _navTile(
              icon: Icons.person_rounded,
              label: 'ملفي',
              badge: 0,
              onTap: () => _openScreen(const ProfileScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navTile({
    required IconData icon,
    required String label,
    required int badge,
    required VoidCallback onTap,
  }) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      radius: 20,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(icon, size: 22, color: SadaColors.accent),
              if (badge > 0)
                Positioned(
                  right: -12,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: SadaColors.danger,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '$badge',
                      style: SadaText.style(size: 10, weight: 700, color: SadaColors.onPrimary),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SadaText.style(size: 12, weight: 600),
          ),
        ],
      ),
    );
  }

  Widget _wordmark() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 2),
      child: Row(
        children: [
          Text('صدى', style: SadaText.display(size: 28, height: 1.2)),
          const SizedBox(width: 10),
          Text('سجّل، شارك، اسمع',
              style: SadaText.style(size: 11.5, color: SadaColors.muted, height: 1.4)),
        ],
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () async {
              await Navigator.of(context).push(
                SadaPageRoute(builder: (_) => const ProfileScreen()),
              );
              await _refresh();
            },
            child: _avatar(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_greeting(),
                    style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                Text(_profile.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SadaText.style(size: 15, weight: 600)),
                if ((_profile.username ?? '').isNotEmpty)
                  Text('@${_profile.username}',
                      textDirection: TextDirection.ltr,
                      style: SadaText.style(size: 11.5, color: SadaColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The one line above his name, tied to the hour he actually opened the app.
  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 5) return 'سهران معاك';
    if (hour < 12) return 'صباح الخير';
    if (hour < 17) return 'نهارك سعيد';
    return 'مساء الخير';
  }

  Widget _avatar() {
    final path = _profile.avatarPath;
    if (path != null && path.isNotEmpty && !isPresetAvatar(path)) {
      final services = SadaScope.of(context);
      return FutureBuilder<String>(
        future: services.profiles.avatarUrl(path),
        builder: (context, snapshot) {
          return SadaAvatar(
            path: path,
            imageUrl: snapshot.data,
            label: _profile.label,
            radius: 20,
          );
        },
      );
    }
    return SadaAvatar(path: path, label: _profile.label, radius: 20);
  }

  Widget _recordPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        child: Column(
          children: [
            _recordStatus(),
            const SizedBox(height: 8),
            Text(
              _durationText(_elapsed),
              textDirection: TextDirection.ltr,
              style: SadaText.display(
                size: 68,
                weight: 400,
                height: 1.08,
                letterSpacing: 2,
                color: _isRecording && _paused ? SadaColors.accent : SadaColors.text,
              ),
            ),
            const SizedBox(height: 14),
            _waveform(),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isRecording)
                  _roundAction(
                    icon: _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    tooltip: _paused ? 'استكمال التسجيل' : 'إيقاف مؤقت',
                    onTap: _busy ? null : _togglePause,
                  )
                else
                  _roundAction(
                    icon: Icons.drive_folder_upload_outlined,
                    tooltip: 'استيراد ملف صوتي',
                    onTap: _busy ? null : _import,
                  ),
                const SizedBox(width: 26),
                GestureDetector(
                  onTap: _busy ? null : _toggleRecording,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, child) {
                      final t = _pulse.value;
                      return Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: _isRecording
                              ? [
                                  BoxShadow(
                                    color: SadaColors.danger.withValues(alpha: 0.30 * (1 - t)),
                                    blurRadius: 18 + 26 * t,
                                    spreadRadius: 4 + 14 * t,
                                  ),
                                ]
                              : null,
                        ),
                        child: child,
                      );
                    },
                    child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: _isRecording
                            ? [SadaColors.danger, SadaColors.accent]
                            : [SadaColors.primary, SadaColors.primary],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (_isRecording ? SadaColors.danger : SadaColors.accent)
                              .withValues(alpha: _isRecording ? 0.45 : 0.28),
                          blurRadius: _isRecording ? 30 : 18,
                          spreadRadius: _isRecording ? 4 : 0,
                        ),
                      ],
                    ),
                    child: Icon(_isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                        color: SadaColors.onPrimary, size: 38),
                    ),
                  ),
                ),
                const SizedBox(width: 26),
                _roundAction(
                  icon: Icons.refresh_rounded,
                  tooltip: 'تحديث',
                  onTap: _busy ? null : _refresh,
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
              const ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(4)),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The line above the clock: a quiet dot when idle, a live one while the mic
  /// is open, so the state is readable without reading a sentence.
  Widget _recordStatus() {
    final color = !_isRecording
        ? SadaColors.muted
        : (_paused ? SadaColors.accent : SadaColors.danger);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: _isRecording
                ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 8, spreadRadius: 2)]
                : null,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          !_isRecording
              ? 'جاهز لتسجيل جديد'
              : (_paused ? 'متوقف مؤقتًا — اضغط الاستكمال' : 'بيتسجل دلوقتي'),
          style: SadaText.style(size: 12, weight: 500, color: color),
        ),
      ],
    );
  }

  /// Real levels from the microphone, newest on the left, so the bars move with
  /// his voice instead of a made-up pattern.
  Widget _waveform() {
    return SizedBox(
      height: 54,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < _levels.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              curve: Curves.easeOut,
              width: 3.4,
              // At rest the bars sit in a soft wave, so the row reads as a
              // waveform waiting for a voice instead of a flat dotted line.
              height: _isRecording
                  ? 4 + _levels[i] * 46
                  : 5 + 9 * (0.5 + 0.5 * math.sin(i * 0.55)),
              margin: const EdgeInsets.symmetric(horizontal: 1.7),
              decoration: BoxDecoration(
                color: (_isRecording ? SadaColors.accent : SadaColors.primary)
                    .withValues(alpha: _isRecording ? 0.5 + _levels[i] * 0.5 : 0.45),
                borderRadius: BorderRadius.circular(9),
              ),
            ),
        ],
      ),
    );
  }

  Widget _roundAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: SadaColors.surface,
            boxShadow: SadaColors.shadow,
          ),
          child: Icon(
            icon,
            size: 22,
            color: onTap == null ? SadaColors.muted : SadaColors.primary,
          ),
        ),
      ),
    );
  }

  Widget _incomingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _incoming.any((r) => r.isPendingShare)
                      ? 'وصلت لك (${_incoming.where((r) => r.isPendingShare).length})'
                      : 'وصلت لك',
                  style: SadaText.display(size: 18),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  SadaPageRoute(builder: (_) => const SharedScreen()),
                ),
                child: const Text('الكل'),
              ),
            ],
          ),
        ),
        ..._incoming.take(3).map((recording) => _tile(recording, incoming: true)),
        const SizedBox(height: 10),
      ],
    );
  }

  /// The bar at the bottom while selecting: how many are picked, and the one
  /// button that shares them all.
  Widget _selectionBar() {
    final count = _selected.length;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: SadaColors.surface,
          border: Border(top: BorderSide(color: SadaColors.border)),
          boxShadow: SadaColors.shadow,
        ),
        child: Row(
          children: [
            Text(
              count == 0
                  ? 'اختار تسجيلات'
                  : (count == 1 ? 'تسجيل واحد مختار' : '$count تسجيلات مختارة'),
              style: SadaText.style(size: 13, weight: 600),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() {
                _selecting = false;
                _selected.clear();
              }),
              child: const Text('إلغاء'),
            ),
            const SizedBox(width: 6),
            FilledButton.icon(
              onPressed: count == 0 || _busy ? null : _shareSelected,
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: const Text('شارك المختار'),
            ),
          ],
        ),
      ),
    );
  }

  /// Sharing several recordings is one decision: one friend, one set of
  /// permissions, and every file goes through the same call a single share
  /// uses, so nothing about consent or RLS changes.
  Future<void> _shareSelected() async {
    if (_selected.isEmpty) return;
    final services = SadaScope.of(context);
    List<FriendEntry> friends;
    try {
      friends = (await services.friends.load()).where((entry) => entry.isAccepted).toList();
    } catch (error) {
      _showMessage(sadaErrorText(error, 'مش قادرين نحمّل الأصدقاء دلوقتي.'));
      return;
    }
    if (!mounted) return;
    if (friends.isEmpty) {
      _showMessage('ضيف صديق الأول عشان تقدر تشارك.');
      return;
    }
    final choice = await showModalBottomSheet<ShareChoice>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ShareSheet(friends: friends),
    );
    if (choice == null || !mounted) return;
    final ids = _selected.toList();
    final recordings = _mine.where((item) => ids.contains(item.id)).toList();
    setState(() => _busy = true);
    var shared = 0;
    var skipped = 0;
    for (final recording in recordings) {
      try {
        await services.shares.share(
          recording: recording,
          recipientId: choice.friendId,
          canDownload: choice.canDownload,
          canViewTranscript: choice.canViewTranscript,
          canReshare: choice.canReshare,
        );
        shared++;
      } catch (_) {
        skipped++;
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _selecting = false;
      _selected.clear();
    });
    _showMessage(shared == 1
        ? 'اتشارك تسجيل واحد.'
        : 'اتشارك $shared تسجيل${skipped > 0 ? ' — $skipped كان متشارك قبل كده' : ''}.');
    await _refresh();
  }

  void _onListenLaterChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Widget _mineSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
          child: Row(
            children: [
              Expanded(
                child: Text('تسجيلاتي', style: SadaText.display(size: 18)),
              ),
              Text(
                  _busyProgress ??
                      (_query.trim().isEmpty
                          ? '${_mine.length} ملف'
                          : '${_visibleMine.length} من ${_mine.length}'),
                  style: SadaText.style(size: 11.5, color: SadaColors.muted)),
              // Always on screen: a filter that only appears after you have
              // used it once looks like the feature does not exist. With
              // nothing saved it is still there, greyed out, and says why.
              IconButton(
                  tooltip: ListenLater.instance.count == 0
                      ? 'مفيش تسجيلات محفوظة في «اسمعلها بعدين» — دوس «بعدين» في أي تسجيل'
                      : (_onlyLater ? 'اعرض كل التسجيلات' : 'اسمعلها بعدين'),
                  icon: Icon(
                    _onlyLater
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 21,
                    color: _onlyLater
                        ? SadaColors.primary
                        : (ListenLater.instance.count == 0 ? SadaColors.muted : null),
                  ),
                  onPressed: ListenLater.instance.count == 0
                      ? null
                      : () => setState(() => _onlyLater = !_onlyLater),
                ),
              if (_visibleMine.length > 1 && !_selecting)
                IconButton(
                  tooltip: 'شغّل الكل',
                  icon: const Icon(Icons.play_circle_outline_rounded, size: 22),
                  onPressed: () => _playAll(_visibleMine),
                ),
              if (_visibleMine.length > 1 && !_selecting)
                IconButton(
                  tooltip: 'تنزيل الكل كملف مضغوط',
                  icon: const Icon(Icons.folder_zip_outlined, size: 20),
                  onPressed: _busy ? null : () => _downloadAll(_visibleMine),
                ),
              if (_mine.length > 1)
                IconButton(
                  tooltip: _selecting ? 'إلغاء التحديد' : 'حدد تسجيلات للمشاركة',
                  icon: Icon(_selecting ? Icons.close_rounded : Icons.checklist_rounded,
                      size: 20),
                  onPressed: () => setState(() {
                    _selecting = !_selecting;
                    _selected.clear();
                  }),
                ),
              if (_mine.length > 1)
                PopupMenuButton<_SortMode>(
                  tooltip: 'ترتيب',
                  icon: const Icon(Icons.sort_rounded, size: 20),
                  initialValue: _sort,
                  onSelected: (value) => setState(() => _sort = value),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: _SortMode.newest, child: Text('الأحدث الأول')),
                    PopupMenuItem(value: _SortMode.oldest, child: Text('الأقدم الأول')),
                    PopupMenuItem(value: _SortMode.longest, child: Text('الأطول الأول')),
                    PopupMenuItem(value: _SortMode.shortest, child: Text('الأقصر الأول')),
                    PopupMenuItem(value: _SortMode.title, child: Text('بالاسم')),
                  ],
                ),
            ],
          ),
        ),
        if (_offline)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: SadaColors.danger.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: SadaColors.danger.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_off_rounded, size: 18, color: SadaColors.danger),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'مفيش نت — دي آخر نسخة محفوظة على الجهاز. '
                      'التشغيل والتنزيل محتاجين نت.',
                      style: SadaText.style(size: 11.5, color: SadaColors.danger),
                    ),
                  ),
                  TextButton(
                    onPressed: _loading ? null : _refresh,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
        if (_mine.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'ابحث في تسجيلاتك',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                filled: true,
                fillColor: SadaColors.surfaceSoft,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        if (_owed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              decoration: BoxDecoration(
                color: SadaColors.accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: SadaColors.accent.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_upload_outlined, size: 20, color: SadaColors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _owed.length == 1
                          ? 'فيه تسجيل على جهازك لسه ما اترفعش (${_owed.first.statusText}).'
                          : 'فيه ${_owed.length} تسجيلات على جهازك لسه ما اترفعوش.',
                      style: SadaText.style(size: 12.5, color: SadaColors.text, height: 1.6),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _retryOwed,
                    child: const Text('حاول تاني'),
                  ),
                ],
              ),
            ),
          ),
        if (_loading)
          const SkeletonList(count: 3)
        else if (_mine.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
              child: Column(
                children: [
                  Icon(Icons.library_music_outlined,
                      size: 36, color: SadaColors.muted),
                  const SizedBox(height: 12),
                  Text('لسه مفيش تسجيلات', style: SadaText.display(size: 19)),
                  const SizedBox(height: 6),
                  Text('اضغط المايك وسجّل أول حاجة، أو استورد ملف صوتي من جهازك.',
                      textAlign: TextAlign.center,
                      style: SadaText.style(
                          size: 12.5, color: SadaColors.muted, height: 1.7)),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const RestoreScreen()),
                    ),
                    icon: const Icon(Icons.cloud_sync_rounded, size: 18),
                    label: const Text('استعادة من السيرفر'),
                  ),
                ],
              ),
            ),
          )
        else if (_visibleMine.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Text('مفيش تسجيل بالاسم ده.',
                textAlign: TextAlign.center,
                style: SadaText.style(size: 12.5, color: SadaColors.muted)),
          )
        else
          ..._visibleMine.map((recording) => _tile(recording, incoming: false)),
      ],
    );
  }

  Widget _tile(Recording recording, {required bool incoming}) {
    final selectable = !incoming && !recording.isPendingShare && recording.isMine;
    final picked = _selected.contains(recording.id);
    return HoverLift(
      child: Container(
      margin: const EdgeInsets.fromLTRB(18, 4, 18, 6),
      decoration: BoxDecoration(
        color: picked ? SadaColors.primary.withValues(alpha: 0.08) : SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: picked ? SadaColors.primary : SadaColors.border),
      ),
      child: ListTile(
        onLongPress: selectable
            ? () => setState(() {
                  _selecting = true;
                  if (!_selected.add(recording.id)) _selected.remove(recording.id);
                })
            : null,
        onTap: _selecting && selectable
            ? () => setState(() {
                  if (!_selected.add(recording.id)) _selected.remove(recording.id);
                })
            : recording.isPendingShare
                ? () => Navigator.of(context).push(
                      SadaPageRoute(builder: (_) => const SharedScreen()),
                    )
                : () => _open(recording),
        leading: _selecting && selectable
            ? Icon(
                picked
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: picked ? SadaColors.primary : SadaColors.muted,
              )
            : CircleAvatar(
                backgroundColor: (_missingAudio.contains(recording.id)
                        ? SadaColors.muted
                        : (incoming ? SadaColors.accent : SadaColors.primary))
                    .withValues(alpha: 0.14),
                child: Icon(
                    _missingAudio.contains(recording.id)
                        ? Icons.cloud_off_rounded
                        : (incoming ? Icons.download_rounded : Icons.play_arrow_rounded),
                    color: _missingAudio.contains(recording.id)
                        ? SadaColors.muted
                        : (incoming ? SadaColors.accent : SadaColors.primary),
                    size: 20),
              ),
        title: Text(recording.title,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: SadaText.style(size: 14)),
        subtitle: Text(
          recording.isPendingShare
              ? 'طلب مشاركة • اضغط للمراجعة'
              : _missingAudio.contains(recording.id)
                  ? ['الصوت مش موجود', recording.sizeText]
                      .where((value) => value.isNotEmpty)
                      .join(' • ')
                  : [recording.durationText, recording.sizeText]
                      .where((value) => value.isNotEmpty)
                      .join(' • '),
          style: SadaText.style(size: 11.5, color: SadaColors.muted),
        ),
        trailing: const Icon(Icons.chevron_left_rounded),
      ),
      ),
    );
  }

  String _durationText(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}


enum _SortMode { newest, oldest, longest, shortest, title }
