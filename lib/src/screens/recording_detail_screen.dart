import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../app.dart';
import '../models.dart';
import '../platform/bytes.dart';
import '../services/share_service.dart';
import '../services/transcript_service.dart';
import '../storage/storage_failure.dart';
import '../theme.dart';
import '../errors.dart';

class RecordingDetailScreen extends StatefulWidget {
  const RecordingDetailScreen({super.key, required this.recording});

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
    _trimStartMs = widget.recording.trimStartMs;
    _trimEndMs = widget.recording.trimEndMs;
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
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

  Future<void> _togglePlay() async {
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() => _playing = false);
        return;
      }
      final url = await SadaScope.of(context).recordings.playUrl(widget.recording);
      // The storage service signs a URL even when the object is gone, so the
      // file is probed before it is handed to the player: a row whose audio
      // disappeared should say so, not fail with a vague playback error.
      if (await _fileIsGone(url)) {
        if (!mounted) return;
        setState(() {
          _audioMissing = true;
          _error = 'الملف الأصلي للتسجيل ده مش موجود على السيرفر.';
        });
        return;
      }
      await _player.play(UrlSource(url));
      // A new source starts at normal speed and at the beginning of the file,
      // so the chosen speed and the start marker are applied again.
      await _player.setPlaybackRate(_speed);
      if (_trimStartMs > 0) {
        await _player.seek(Duration(milliseconds: _trimStartMs));
      }
      if (mounted) setState(() => _playing = true);
    } catch (error) {
      if (!mounted) return;
      if (_isMissingFile(error)) {
        setState(() {
          _audioMissing = true;
          _error = 'الملف الأصلي للتسجيل ده مش موجود على السيرفر.';
        });
        return;
      }
      setState(() => _error = _readable(error, 'مش قادرين نشغّل التسجيل'));
    }
  }

  /// True when the storage service answers 404 for this object. A network or
  /// permission problem is not the same thing, so only a clear 404 counts.
  Future<bool> _fileIsGone(String url) async {
    try {
      final response = await http.get(
        Uri.parse(url),
        headers: const {'Range': 'bytes=0-0'},
      );
      return response.statusCode == 404;
    } catch (_) {
      return false;
    }
  }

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
    final result = await showModalBottomSheet<_ShareChoice>(
      context: context,
      backgroundColor: const Color(0xFF11162B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _ShareSheet(friends: friends),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      await services.shares.share(
        recording: widget.recording,
        recipientId: result.friendId,
        canDownload: result.canDownload,
        canViewTranscript: result.canViewTranscript,
        canReshare: result.canReshare,
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت المشاركة.')));
    } on AlreadySharedException {
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('متشارك معاه بالفعل — الصلاحيات ظاهرة تحت.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = sadaErrorText(error, 'مش قادرين نعمل المشاركة.'));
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
          button('تغيير الاسم', Icons.edit_outlined, _rename),
          button('صورة الغلاف', Icons.image_outlined, _pickCover),
        ],
        if (recording.isMine || recording.canDownload)
          button('تنزيل', Icons.download_rounded, _download),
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
    if (meta.isEmpty && notes.isEmpty) {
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
                  border: Border.all(color: SadaColors.border),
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
                          Icon(Icons.cloud_off_rounded,
                              size: 34, color: SadaColors.muted),
                          const SizedBox(height: 8),
                          Text(
                            'الملف الأصلي للتسجيل ده مش موجود على السيرفر.',
                            textAlign: TextAlign.center,
                            style: SadaText.style(size: 12.5, color: SadaColors.muted),
                          ),
                        ],
                      )
                    else
                      IconButton.filled(
                        onPressed: _togglePlay,
                        iconSize: 34,
                        padding: const EdgeInsets.all(18),
                        icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: _totalMs == 0
                          ? 0
                          : (_position.inMilliseconds / _totalMs).clamp(0.0, 1.0),
                      minHeight: 3,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$_positionText / '
                      '${_totalMs == 0 ? (recording.durationText.isEmpty ? '--:--' : recording.durationText) : _format(Duration(milliseconds: _totalMs))}',
                      // Position first, total second, left to right: in an RTL
                      // line the two clock values swap places and read backwards.
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: SadaColors.muted, fontSize: 12),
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

class _ShareChoice {
  const _ShareChoice({
    required this.friendId,
    required this.canDownload,
    required this.canViewTranscript,
    required this.canReshare,
  });

  final String friendId;
  final bool canDownload;
  final bool canViewTranscript;
  final bool canReshare;
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.friends});

  final List<FriendEntry> friends;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  String? _selected;
  bool _download = false;
  bool _transcript = false;
  bool _reshare = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('شارك التسجيل', style: SadaText.display(size: 20)),
          const SizedBox(height: 4),
          Text('اختار صديق وحدد الصلاحيات.',
              style: SadaText.style(size: 12.5, color: SadaColors.muted)),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: widget.friends.length,
              itemBuilder: (context, index) {
                final friend = widget.friends[index];
                final selected = _selected == friend.profile.id;
                return ListTile(
                  onTap: () => setState(() => _selected = friend.profile.id),
                  leading: Icon(selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded),
                  title: Text(friend.profile.label),
                  subtitle: Text('@${friend.profile.username ?? ''}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 11)),
                );
              },
            ),
          ),
          SwitchListTile(
            value: _download,
            onChanged: (value) => setState(() => _download = value),
            title: const Text('السماح بالتنزيل'),
          ),
          SwitchListTile(
            value: _transcript,
            onChanged: (value) => setState(() => _transcript = value),
            title: const Text('السماح برؤية النص'),
          ),
          SwitchListTile(
            value: _reshare,
            onChanged: (value) => setState(() => _reshare = value),
            title: const Text('السماح بإعادة المشاركة'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _selected == null
                ? null
                : () => Navigator.pop(
                      context,
                      _ShareChoice(
                        friendId: _selected!,
                        canDownload: _download,
                        canViewTranscript: _transcript,
                        canReshare: _reshare,
                      ),
                    ),
            child: const Text('مشاركة'),
          ),
        ],
      ),
    );
  }
}
