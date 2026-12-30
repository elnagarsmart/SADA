import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../models.dart';
import '../open_link.dart';
import '../platform/bytes.dart';
import '../services/audio_cleanup.dart';
import '../services/listen_later.dart';
import '../services/playback_queue.dart';
import '../services/share_link_service.dart';
import '../services/share_service.dart';
import '../services/whatsapp_share.dart';
import '../services/transcript_service.dart';
import '../storage/audio_probe.dart';
import '../storage/storage_failure.dart';
import '../theme.dart';
import '../widgets/sada_page_route.dart';
import '../widgets/share_link_dialog.dart';
import '../widgets/share_sheet.dart';
import '../errors.dart';

class RecordingDetailScreen extends StatefulWidget {
  const RecordingDetailScreen({super.key, required this.recording, this.autoPlay = false});

  /// True when the screen was opened by «شغّل الكل»: the first recording
  /// starts on its own, and the rest follow when each one ends.
  final bool autoPlay;

  final Recording recording;

  @override
  State<RecordingDetailScreen> createState() => _RecordingDetailScreenState();
}

class _RecordingDetailScreenState extends State<RecordingDetailScreen> {
  final AudioPlayer _player = AudioPlayer();
  List<TranscriptSegment> _segments = const [];
  /// The row exists but its audio is gone from storage: say so instead of
  /// offering a play button that fails with a 404.
  bool _audioMissing = false;
  List<ShareEntry> _shares = const [];
  bool _playing = false;
  bool _busy = false;
  late String _title = widget.recording.title;
  late Recording _recording = widget.recording;
  String? _error;
  Duration _position = Duration.zero;
  Duration _total = Duration.zero;
  double _speed = 1.0;
  String? _coverUrl;
  int _trimStartMs = 0;
  int? _trimEndMs;
  int? _storedSeconds;
  /// The player keeps one source for the whole visit: pausing and pressing
  /// play again resumes the file it already has instead of downloading it a
  /// second time, and the file is fetched in the background as soon as the
  /// screen opens so the first tap plays straight away.
  String? _sourceUrl;
  bool _sourceReady = false;
  bool _preparing = false;
  bool? _missingOnServer;
  /// While a finger is on the seek bar the thumb follows the finger and the
  /// player is left alone; the seek happens once on release.
  bool _scrubbing = false;
  double _scrubMs = 0;

  /// The length stored with the recording is the one we wrote when it was
  /// uploaded, so it wins: on web the player can report a partial duration
  /// while it is still buffering, which made the total read 00:00.
  int get _totalMs {
    final stored = (_storedSeconds ?? widget.recording.durationSeconds ?? 0) * 1000;
    if (stored > 0) return stored;
    return _total.inMilliseconds;
  }

  String get _positionText {
    final total = _totalMs;
    final ms = total > 0 ? _position.inMilliseconds.clamp(0, total) : _position.inMilliseconds;
    return _format(Duration(milliseconds: ms));
  }

  @override
  void initState() {
    super.initState();
    if (!ListenLater.instance.isLoaded) {
      ListenLater.instance.load().then((_) {
        if (mounted) setState(() {});
      });
    }
    _trimStartMs = widget.recording.trimStartMs;
    _trimEndMs = widget.recording.trimEndMs;
    _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() => _playing = false);
      // A run through the list continues on its own; a single recording stops.
      final next = PlaybackQueue.instance.advance();
      if (next != null && mounted) {
        Navigator.of(context).pushReplacement(
          SadaPageRoute(
            builder: (_) => RecordingDetailScreen(recording: next, autoPlay: true),
          ),
        );
      }
    });
    _player.onPositionChanged.listen((value) {
      if (!mounted) return;
      final end = _trimEndMs;
      if (end != null && value.inMilliseconds >= end) {
        // The marked end is where this recording stops; the file keeps going.
        _player.pause();
        _player.seek(Duration(milliseconds: _trimStartMs));
        setState(() {
          _position = Duration(milliseconds: _trimStartMs);
          _playing = false;
        });
        return;
      }
      setState(() => _position = value);
    });
    _player.onDurationChanged.listen((value) {
      if (mounted) setState(() => _total = value);
    });
    _load();
    _prepareSource().then((_) {
      if (!mounted) return;
      if (widget.autoPlay && _sourceReady && !_playing) {
        _togglePlay();
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final services = SadaScope.of(context);
      final stored = widget.recording.durationSeconds ??
          await services.recordings.durationOf(widget.recording.id);
      final segments = (widget.recording.canViewTranscript || widget.recording.isMine)
          ? await services.transcripts.forRecording(widget.recording.id)
          : <TranscriptSegment>[];
      final shares = widget.recording.isMine
          ? await services.shares.sharesFor(widget.recording)
          : <ShareEntry>[];
      String? cover;
      final coverPath = widget.recording.coverPath;
      if (coverPath != null && coverPath.isNotEmpty) {
        try {
          cover = await services.recordings.coverUrl(coverPath);
        } catch (_) {
          // A cover that will not load is not worth an error on the screen.
          cover = null;
        }
      }
      if (!mounted) return;
      setState(() {
        _storedSeconds = stored;
        _segments = segments;
        _shares = shares;
        _coverUrl = cover;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error, 'مش قادرين نحمّل التسجيل'));
    }
  }

  /// Signs the link and hands it to the player before the user asks, so the
  /// play button is a resume rather than the start of a download.
  Future<void> _prepareSource() async {
    if (_preparing || _sourceReady) return;
    _preparing = true;
    try {
      final url = await SadaScope.of(context).recordings.playUrl(widget.recording);
      if (!mounted) return;
      _sourceUrl = url;
      final gone = _missingOnServer ?? await _fileIsGone(url);
      if (!mounted) return;
      if (gone) {
        setState(() {
          _missingOnServer = true;
          _audioMissing = true;
          _error = 'الملف الصوتي للتسجيل ده مش متاح — يبدو إنه اتمسح ومابقاش على السيرفر. النص والبيانات لسه موجودين.';
        });
        return;
      }
      _missingOnServer = false;
      // setSourceUrl only buffers; nothing plays until the user says so.
      await _player.setSourceUrl(url);
      await _player.setPlaybackRate(_speed);
      if (_trimStartMs > 0) {
        await _player.seek(Duration(milliseconds: _trimStartMs));
      }
      if (!mounted) return;
      setState(() => _sourceReady = true);
    } catch (_) {
      // A failed warm-up is not an error the user needs: the play button
      // falls back to loading the file itself and reports what went wrong.
    } finally {
      _preparing = false;
    }
  }

  Future<void> _togglePlay() async {
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() => _playing = false);
        return;
      }
      if (_missingOnServer == true) {
        setState(() {
          _audioMissing = true;
          _error = 'الملف الصوتي للتسجيل ده مش متاح — يبدو إنه اتمسح ومابقاش على السيرفر. النص والبيانات لسه موجودين.';
        });
        return;
      }
      if (_sourceReady) {
        // The file is already buffered: this is the instant path.
        setState(() => _playing = true);
        await _player.resume();
        return;
      }
      // Not warm yet: show the spinner and let the warm-up finish the job.
      if (mounted) setState(() => _preparing = true);
      await _prepareSource();
      if (!mounted) return;
      setState(() => _preparing = false);
      if (_sourceReady) {
        setState(() => _playing = true);
        await _player.resume();
        return;
      }
      if (_missingOnServer == true) return;
      // The warm-up could not run (offline, expired link): play directly and
      // let any failure be reported the way it always was.
      final url = _sourceUrl ??
          await SadaScope.of(context).recordings.playUrl(widget.recording);
      if (await _fileIsGone(url)) {
        if (!mounted) return;
        setState(() {
          _missingOnServer = true;
          _audioMissing = true;
          _error = 'الملف الصوتي للتسجيل ده مش متاح — يبدو إنه اتمسح ومابقاش على السيرفر. النص والبيانات لسه موجودين.';
        });
        return;
      }
      await _player.play(UrlSource(url));
      await _player.setPlaybackRate(_speed);
      if (_trimStartMs > 0) {
        await _player.seek(Duration(milliseconds: _trimStartMs));
      }
      if (mounted) setState(() => _playing = true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _preparing = false);
      if (_isMissingFile(error)) {
        setState(() {
          _missingOnServer = true;
          _audioMissing = true;
          _error = 'الملف الصوتي للتسجيل ده مش متاح — يبدو إنه اتمسح ومابقاش على السيرفر. النص والبيانات لسه موجودين.';
        });
        return;
      }
      setState(() => _error = _readable(error, 'مش قادرين نشغّل التسجيل'));
    }
  }

  /// Seeks to a point on the bar. Works while paused too, so the user can
  /// place the thumb exactly where they want before pressing play.
  Future<void> _seekTo(int ms) async {
    final total = _totalMs;
    var target = ms;
    if (target < 0) target = 0;
    if (total > 0 && target > total) target = total;
    if (mounted) setState(() => _position = Duration(milliseconds: target));
    try {
      await _player.seek(Duration(milliseconds: target));
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error, 'مش قادرين ننقل المكان في التسجيل'));
    }
  }

  /// Jump forward or back inside the recording: half a minute back to rehear a
  /// word, ten seconds forward to skip a pause. It never seeks past the start
  /// or the end of the file, and it keeps a paused player paused.
  Future<void> _seekBy(int seconds) async {
    final total = _totalMs;
    var target = _position.inMilliseconds + seconds * 1000;
    if (target < 0) target = 0;
    if (total > 0 && target > total) target = total;
    try {
      await _player.seek(Duration(milliseconds: target));
      if (!mounted) return;
      setState(() => _position = Duration(milliseconds: target));
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error, 'مش قادرين ننقل المكان في التسجيل'));
    }
  }

  /// True when the storage service answers 404 for this object. A network or
  /// permission problem is not the same thing, so only a clear 404 counts.
  Future<bool> _fileIsGone(String url) => audioMissingAt(url);

  /// A recording row can outlive its file (an upload that never finished, a
  /// bucket cleanup). That is not a network problem and not the person's fault.
  bool _isMissingFile(Object error) {
    if (error is StorageFailure) {
      return error.status == 404 || error.code == 'no_file' || error.code == 'not_found';
    }
    return false;
  }

  String _speedLabel(double value) =>
      value == value.roundToDouble() ? '${value.toInt()}×' : '$value×';

  Future<void> _setSpeed(double value) async {
    try {
      await _player.setPlaybackRate(value);
      if (mounted) setState(() => _speed = value);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error, 'مش قادرين نغيّر السرعة'));
    }
  }

  Future<void> _pickCover() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: kIsWeb,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final picked = result.files.single;
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        bytes = await readFileBytes(picked.path!);
      }
      if (bytes == null) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = 'مش قادرين نوصل للصورة.';
          });
        }
        return;
      }
      final extension = (picked.extension ?? 'jpg').toLowerCase() == 'png' ? 'png' : 'jpg';
      final services = SadaScope.of(context);
      final path = await services.recordings.uploadCover(widget.recording, bytes, extension);
      final url = await services.recordings.coverUrl(path);
      if (!mounted) return;
      setState(() => _coverUrl = url);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error, 'مش قادرين نحفظ صورة الغلاف'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _trimEndOrDefault {
    final end = _trimEndMs;
    if (end != null && end > 0) return end;
    return _totalMs;
  }

  String _clock(int ms) => _format(Duration(milliseconds: ms));

  Future<void> _saveTrim(int startMs, int? endMs) async {
    final previousStart = _trimStartMs;
    final previousEnd = _trimEndMs;
    setState(() {
      _trimStartMs = startMs;
      _trimEndMs = endMs;
      _busy = true;
      _error = null;
    });
    try {
      await SadaScope.of(context)
          .recordings
          .setTrim(widget.recording, startMs: startMs, endMs: endMs);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _trimStartMs = previousStart;
        _trimEndMs = previousEnd;
        _error = _readable(error, 'مش قادرين نحفظ المقطع');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Where playback starts: the current position, kept inside the window.
  Future<void> _markStart() async {
    final total = _totalMs;
    var start = _position.inMilliseconds;
    if (start < 0) start = 0;
    if (total > 0 && start > total) start = total;
    final end = _trimEndMs;
    if (end != null && start >= end) {
      // Moving the start past the end clears the end marker instead of saving
      // a window that would be empty.
      await _saveTrim(start, null);
      return;
    }
    await _saveTrim(start, end);
  }

  /// Where playback stops: the current position.
  Future<void> _markEnd() async {
    final end = _position.inMilliseconds;
    if (end <= _trimStartMs) {
      if (mounted) {
        setState(() => _error = 'حدد النهاية بعد البداية.');
      }
      return;
    }
    await _saveTrim(_trimStartMs, end);
  }

  /// Back to the whole file.
  Future<void> _resetTrim() => _saveTrim(0, null);

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف التسجيل؟'),
        content: const Text('هيتحذف التسجيل الأصلي من حسابك ومن أي مشاركة.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).recordings.delete(widget.recording);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = sadaErrorText(error, 'مش قادرين نحذف التسجيل.');
      });
    }
  }

  /// Sends the recording's name and length to WhatsApp, with the app's
  /// address. There is no public link to the audio: a share lives inside the
  /// app for the people the owner chose, so the message says where to look.
  Future<void> _shareOnWhatsApp() async {
    final recording = widget.recording;
    final message = WhatsAppShare.message(
      title: recording.title,
      durationSeconds: recording.durationSeconds ?? 0,
      sharedWithThem: _shares.isNotEmpty,
      segmentStartMs: _trimStartMs,
      segmentEndMs: _trimEndMs,
    );
    await openUpdateLink(WhatsAppShare.link(message));
  }

  /// «تنظيف الصوت»: a free, on-device pass over the audio. It never touches the
  /// original: the result is a new file saved next to the app's downloads, and
  /// the person decides whether to keep it.
  Future<void> _cleanAudio() async {
    if (!supportsAudioCleanup) {
      _show('تنظيف الصوت متاح في المتصفح بس دلوقتي.');
      return;
    }
    final services = SadaScope.of(context);
    setState(() => _busy = true);
    try {
      final url = await services.recordings.downloadUrl(_recording);
      final original = await readFileBytes(url);
      final cleaned = await cleanAudio(original);
      final name = '${_title.trim().isEmpty ? 'تسجيل' : _title.trim()}-نظيف.wav';
      final path = await saveDownload(cleaned, name);
      _show('الملف النظيف اتحفظ في: $path — الأصل زي ما هو.');
    } catch (error) {
      if (!mounted) return;
      _show(sadaErrorText(error, 'مش قادرين ننظف الصوت دلوقتي'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// «لينك»: a link that opens this one recording for whoever holds it, for
  /// seven days by default, and revocable at any time.
  Future<void> _shareLinkSheet() async {
    final services = SadaScope.of(context);
    final links = ShareLinkService(services.client);
    setState(() => _busy = true);
    List<ShareLink> existing;
    try {
      existing = await links.forRecording(_recording.id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _show(sadaErrorText(error, 'مش قادرين نجيب لينكات المشاركة'));
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    final created = await showDialog<ShareLink>(
      context: context,
      builder: (context) => ShareLinkDialog(
        recording: _recording,
        service: links,
        existing: existing,
      ),
    );
    if (created == null || !mounted) return;
    await Clipboard.setData(ClipboardData(text: created.url));
    if (!mounted) return;
    _show('اللينك اتنسخ: ${created.url}');
  }

  Future<void> _shareSheet() async {
    final services = SadaScope.of(context);
    List<FriendEntry> friends;
    try {
      friends = (await services.friends.load()).where((entry) => entry.isAccepted).toList();
    } catch (error) {
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل المشاركات دلوقتي.'));
      return;
    }
    if (!mounted) return;
    if (friends.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ضيف صديق الأول عشان تقدر تشارك معاه.')),
      );
      return;
    }
    final choices = await showModalBottomSheet<List<ShareChoice>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ShareSheet(friends: friends),
    );
    if (choices == null || choices.isEmpty) return;
    setState(() => _busy = true);
    // One share per person, and one summary at the end: telling him "تمت
    // المشاركة" three times for one press is noise, and stopping at the first
    // person who already had it would leave the rest unshared.
    var shared = 0;
    var already = 0;
    final failed = <String>[];
    try {
      for (final choice in choices) {
        try {
          await services.shares.share(
            recording: widget.recording,
            recipientId: choice.friendId,
            canDownload: choice.canDownload,
            canViewTranscript: choice.canViewTranscript,
            canReshare: choice.canReshare,
          );
          shared++;
        } on AlreadySharedException {
          already++;
        } catch (_) {
          failed.add(choice.friendId);
        }
      }
      await _load();
      if (!mounted) return;
      final parts = <String>[];
      if (shared > 0) parts.add('اتشارك مع $shared');
      if (already > 0) parts.add('$already كان متشارك بالفعل');
      if (failed.isNotEmpty) parts.add('${failed.length} ماتشاركش');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(parts.isEmpty ? 'مفيش حاجة اتشاركت.' : '${parts.join(' · ')}.')),
      );
      if (failed.isNotEmpty) {
        setState(() => _error = 'مشاركة ${failed.length} من الأصدقاء ماتمّتش — جرب تاني.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(ShareEntry share) async {
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).shares.revoke(share.id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل المشاركات دلوقتي.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// A storage failure already reads as an Arabic sentence; anything else keeps
  /// its technical detail behind the action's own wording.
  String _readable(Object error, String fallback) => sadaErrorText(error, fallback);

  Future<void> _download() async {
    if (!supportsFileDownload) {
      _show('التنزيل المباشر متاح في تطبيقات الجوال والكمبيوتر.');
      return;
    }
    setState(() => _busy = true);
    try {
      final url = await SadaScope.of(context).recordings.downloadUrl(widget.recording);
      final bytes = await readFileBytes(url);
      final extension = widget.recording.storagePath.split('.').last;
      final path = await saveDownload(bytes, '$_title.$extension');
      final trimmed = _trimStartMs > 0 || _trimEndMs != null;
      _show(trimmed
          ? 'الملف اتحفظ في: $path — الأصلي كامل، مش المقطع.'
          : 'الملف اتحفظ في: $path');
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _readable(error, 'مش قادرين ننزّل الملف'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: _title);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اسم التسجيل'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (value == null || value.isEmpty || value == _title) return;
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).recordings.rename(widget.recording, value);
      if (!mounted) return;
      setState(() => _title = value);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نغيّر الاسم.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addSegment() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة نص للتسجيل'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'النص'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (value == null || value.isEmpty) return;
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).transcripts.addSegment(
            recordingId: widget.recording.id,
            text: value,
            startMs: _position.inMilliseconds,
          );
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحمّل المشاركات دلوقتي.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The whole transcript as plain text, timestamps first, so it can be
  /// pasted into a message or a document.
  Future<void> _copyTranscript() async {
    final text = _segments.map((s) => '${s.stamp}  ${s.text}').join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    _showMessage('النص اتنسخ.');
  }

  void _showMessage(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(value),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ));
  }

  /// Machine transcription of the whole recording. It never overwrites text
  /// the person typed themselves; the server only replaces its own segments.
  Future<void> _transcribe() async {
    setState(() => _busy = true);
    try {
      final count = await SadaScope.of(context).transcripts.transcribe(widget.recording.id);
      await _load();
      if (!mounted) return;
      _showMessage(count == 0
          ? 'مفيش كلام اتفرّغ من التسجيل ده.'
          : 'اتفرّغ التسجيل: $count مقطع.');
    } on TranscribeNotConfigured {
      if (!mounted) return;
      _showMessage('التفريغ الآلي لسه مش متظبط على السيرفر.');
    } on TranscribeTooLarge {
      if (!mounted) return;
      _showMessage('التسجيل طويل على التفريغ في مرة واحدة.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(sadaErrorText(error, 'مش قادرين نكتب نص التسجيل.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteSegment(String id) async {
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).transcripts.deleteSegment(id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نحذف النص.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// «اسمعلها بعدين»: a local reminder, so a long recording can be left for
  /// later without it disappearing among the rest.
  Future<void> _toggleListenLater(Recording recording) async {
    final saved = await ListenLater.instance.toggle(recording.id);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(saved
          ? 'حفظناها في «اسمعلها بعدين»'
          : 'شيلناها من «اسمعلها بعدين»'),
      duration: const Duration(seconds: 2),
    ));
  }

  /// What he can do with this recording, in words. The bar used to hold five
  /// bare icons; on a phone that is five guesses.
  Widget _actionRow(Recording recording) {
    Widget button(String label, IconData icon, VoidCallback onTap,
        {bool danger = false}) {
      final color = danger ? SadaColors.danger : SadaColors.text;
      return OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 18, color: color),
        label: Text(label, style: SadaText.style(size: 13, weight: 600, color: color)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: BorderSide(
              color: danger
                  ? SadaColors.danger.withValues(alpha: 0.5)
                  : SadaColors.border),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (recording.isMine) ...[
          button('مشاركة', Icons.ios_share_rounded, _shareSheet),
          button('واتساب', Icons.chat_rounded, _shareOnWhatsApp),
          button('لينك', Icons.link_rounded, _shareLinkSheet),
          button('تغيير الاسم', Icons.edit_outlined, _rename),
          button('صورة الغلاف', Icons.image_outlined, _pickCover),
        ],
        if (recording.isMine || recording.canDownload)
          button('تنزيل', Icons.download_rounded, _download),
        if (supportsAudioCleanup && (recording.isMine || recording.canDownload))
          button('تنظيف الصوت', Icons.auto_fix_high_rounded, _cleanAudio),
        if (recording.isMine || recording.canListen)
          button(
            ListenLater.instance.contains(recording.id) ? 'مش بعدين' : 'بعدين',
            Icons.schedule_rounded,
            () => _toggleListenLater(recording),
          ),
        if (recording.isMine)
          button('حذف', Icons.delete_outline_rounded, _delete, danger: true),
      ],
    );
  }

  /// Collector, reader and date, as he asked them to appear with the recording
  /// and inside any share. The owner can edit them; a recipient only reads.
  Widget _metaCard(Recording recording) {
    final meta = recording.meta;
    final notes = recording.notes.trim();
    final segment =
        WhatsAppShare.segmentLabel(recording.trimStartMs, recording.trimEndMs);
    if (meta.isEmpty && notes.isEmpty && segment == null) {
      return const SizedBox.shrink();
    }
    Widget chip(String label, String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: SadaColors.surfaceSoft,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: SadaColors.border),
          ),
          child: Text('$label: $value',
              style: SadaText.style(size: 11.5, color: SadaColors.text)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if ((meta.collector ?? '').isNotEmpty) chip('الجامع', meta.collector!),
            if ((meta.reader ?? '').isNotEmpty) chip('القارئ', meta.reader!),
            if ((meta.recordedOn ?? '').isNotEmpty) chip('التاريخ', meta.recordedOn!),
          ],
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(notes, style: SadaText.style(size: 12, color: SadaColors.muted, height: 1.7)),
        ],
        if (segment != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: chip('المقطع', segment),
          ),
        ],
        if (recording.isMine) ...[
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _editMeta(recording),
              icon: const Icon(Icons.edit_note_rounded, size: 18),
              label: const Text('تعديل البيانات'),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _editMeta(Recording recording) async {
    final meta = recording.meta;
    final collector = TextEditingController(text: meta.collector ?? '');
    final reader = TextEditingController(text: meta.reader ?? '');
    final date = TextEditingController(text: meta.recordedOn ?? '');
    final notes = TextEditingController(text: recording.notes);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('بيانات التسجيل'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: collector,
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
                decoration: const InputDecoration(labelText: 'التاريخ'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notes,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'ملاحظاتك'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final services = SadaScope.of(context);
      final encoded = RecordingMeta(
        collector: collector.text,
        reader: reader.text,
        recordedOn: date.text,
      ).encode(notes.text);
      await services.recordings.updateDescription(recording.id, encoded);
      if (!mounted) return;
      setState(() {
        _recording = Recording.fromMap({
          ...recording.toMap(),
          'description': encoded,
        });
      });
    } catch (error) {
      if (mounted) setState(() => _error = sadaErrorText(error, 'مش قادرين نحفظ البيانات.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recording = _recording;
    return Scaffold(
      appBar: AppBar(
        title: Text(_title, maxLines: 2, overflow: TextOverflow.ellipsis),
        actions: const [],
      ),
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: SadaColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: SadaColors.shadow,
                ),
                child: Column(
                  children: [
                    if (_coverUrl != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.network(
                          _coverUrl!,
                          height: 170,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_audioMissing)
                      Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: SadaColors.muted.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.cloud_off_rounded, size: 16, color: SadaColors.muted),
                                const SizedBox(width: 6),
                                Text('الصوت مش موجود',
                                    style: SadaText.style(size: 12, color: SadaColors.muted)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'التسجيل ده محفوظ في حسابك لكن الصوت بتاعه ما وصلش وقت الرفع، فمفيش حاجة تتشغل. البيانات والنص لسه موجودين.',
                            textAlign: TextAlign.center,
                            style: SadaText.style(size: 12.5, color: SadaColors.muted),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _delete,
                            icon: const Icon(Icons.delete_outline_rounded, size: 18),
                            label: const Text('امسح التسجيل'),
                          ),
                        ],
                      )
                    else
                      IconButton.filled(
                        onPressed: _preparing && !_playing ? null : _togglePlay,
                        iconSize: 34,
                        padding: const EdgeInsets.all(18),
                        icon: _preparing && !_playing
                            ? const SizedBox(
                                width: 26,
                                height: 26,
                                child: CircularProgressIndicator(strokeWidth: 2.4),
                              )
                            : Icon(_playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded),
                      ),
                    const SizedBox(height: 6),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                      ),
                      child: Slider(
                        value: (_scrubbing ? _scrubMs : _position.inMilliseconds.toDouble())
                            .clamp(0, _totalMs == 0 ? 1 : _totalMs.toDouble()),
                        max: _totalMs == 0 ? 1 : _totalMs.toDouble(),
                        onChanged: _totalMs == 0
                            ? null
                            : (value) => setState(() {
                                  _scrubbing = true;
                                  _scrubMs = value;
                                }),
                        onChangeEnd: _totalMs == 0
                            ? null
                            : (value) {
                                setState(() {
                                  _scrubbing = false;
                                  _scrubMs = value;
                                });
                                _seekTo(value.round());
                              },
                      ),
                    ),
                    Text(
                      '$_positionText / '
                      '${_totalMs == 0 ? (recording.durationText.isEmpty ? '--:--' : recording.durationText) : _format(Duration(milliseconds: _totalMs))}',
                      // Position first, total second, left to right: in an RTL
                      // line the two clock values swap places and read backwards.
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: SadaColors.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final step in const [-30, -10, -5, 5, 10, 30])
                          OutlinedButton(
                            onPressed: _totalMs == 0 ? null : () => _seekBy(step),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(52, 36),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              foregroundColor: SadaColors.text,
                              side: BorderSide(color: SadaColors.border),
                            ),
                            child: Text(
                              step > 0 ? '+${step}s' : '${step}s',
                              textDirection: TextDirection.ltr,
                              style: SadaText.style(size: 12.5, weight: 600),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        for (final option in const [0.5, 1.0, 1.5, 2.0])
                          ChoiceChip(
                            label: Text(_speedLabel(option)),
                            selected: _speed == option,
                            onSelected: (_) => _setSpeed(option),
                          ),
                      ],
                    ),
                    if (recording.isMine) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        children: [
                          TextButton.icon(
                            onPressed: _busy ? null : _markStart,
                            icon: const Icon(Icons.first_page_rounded, size: 18),
                            label: const Text('البداية هنا'),
                          ),
                          TextButton.icon(
                            onPressed: _busy ? null : _markEnd,
                            icon: const Icon(Icons.last_page_rounded, size: 18),
                            label: const Text('النهاية هنا'),
                          ),
                          if (_trimStartMs > 0 || _trimEndMs != null)
                            TextButton.icon(
                              onPressed: _busy ? null : _resetTrim,
                              icon: const Icon(Icons.restart_alt_rounded, size: 18),
                              label: const Text('الطول الكامل'),
                            ),
                        ],
                      ),
                      if (_trimStartMs > 0 || _trimEndMs != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            'المقطع من ${_clock(_trimStartMs)} إلى ${_clock(_trimEndOrDefault)}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(color: SadaColors.muted, fontSize: 11.5),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            'التنزيل بيجيب الملف الأصلي كامل.',
                            style: SadaText.style(size: 11, color: SadaColors.muted),
                          ),
                        ),
                      ],
                    ],
                    if (!recording.isMine) ...[
                      const SizedBox(height: 10),
                      Text(
                        recording.canDownload
                            ? 'مشاركة من صاحب التسجيل — الاستماع والتنزيل مسموح'
                            : 'مشاركة من صاحب التسجيل — الاستماع فقط',
                        style: TextStyle(color: SadaColors.muted, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style: SadaText.style(size: 12.5, color: SadaColors.danger)),
              ],
              const SizedBox(height: 14),
              _metaCard(recording),
              const SizedBox(height: 14),
              _actionRow(recording),
              if (recording.isMine) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text('المشاركات', style: SadaText.display(size: 18)),
                    ),
                    Text('${_shares.length}',
                        style: SadaText.style(size: 12, color: SadaColors.muted)),
                  ],
                ),
                const SizedBox(height: 8),
                if (_shares.isEmpty)
                  Text('مفيش مشاركات لحد الآن.',
                      style: SadaText.style(size: 12.5, color: SadaColors.muted))
                else
                  ..._shares.map((share) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: SadaColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: ListTile(
                          title: Text(share.recipient?.label ?? 'مستخدم'),
                          subtitle: Text(
                            share.status == 'pending'
                                ? 'بانتظار موافقة ${share.recipient?.label ?? 'الصديق'} • ${share.permissionsText}'
                                : share.permissionsText,
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: IconButton(
                            tooltip: 'إلغاء المشاركة',
                            onPressed: _busy ? null : () => _revoke(share),
                            icon: const Icon(Icons.link_off_rounded),
                          ),
                        ),
                      )),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text('النص والتفريغ', style: SadaText.display(size: 18)),
                  ),
                  if (recording.isMine)
                    TextButton.icon(
                      onPressed: _busy ? null : _transcribe,
                      icon: const Icon(Icons.graphic_eq_rounded, size: 18),
                      label: const Text('فرّغ التسجيل'),
                    ),
                  if (_segments.isNotEmpty)
                    TextButton.icon(
                      onPressed: _copyTranscript,
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('انسخ النص'),
                    ),
                  if (recording.isMine)
                    TextButton.icon(
                      onPressed: _busy ? null : _addSegment,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('إضافة'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_segments.isEmpty)
                Text('مفيش نص محفوظ للتسجيل ده.',
                    style: SadaText.style(size: 12.5, color: SadaColors.muted))
              else
                ..._segments.map((segment) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: SadaColors.surfaceSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(segment.stamp,
                              style: TextStyle(color: SadaColors.accent, fontSize: 12)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(segment.text, style: const TextStyle(height: 1.6)),
                                if (segment.source == 'auto')
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text('تفريغ آلي',
                                        style: SadaText.style(
                                            size: 10.5, color: SadaColors.muted)),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'حذف النص',
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            onPressed: _busy ? null : () => _deleteSegment(segment.id),
                            icon: Icon(Icons.close, color: SadaColors.muted),
                          ),
                        ],
                      ),
                    )),
            ],
          ),
        ),
      ),
    );
  }

  String _format(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
