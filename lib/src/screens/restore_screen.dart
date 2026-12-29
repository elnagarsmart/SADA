import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../app.dart';
import '../errors.dart';
import '../models.dart';
import '../storage/audio_length.dart';
import '../storage/audio_probe.dart';
import '../storage/upload_queue.dart';
import '../theme.dart';
import '../widgets/page_body.dart';

/// What the server actually has, recording by recording.
///
/// The list on the home screen is built from rows, and a row can outlive its
/// audio. This screen asks the storage itself for each file, so the answer is
/// the server's, not the app's: «الصوت موجود على السيرفر» only when the bytes
/// come back, and a restore button that puts the file on this device again —
/// which is the whole point after a reinstall or a wiped cache.
class RestoreScreen extends StatefulWidget {
  const RestoreScreen({super.key});

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

enum _State { checking, present, missing, failed }

class _Row {
  _Row(this.recording);
  final Recording recording;
  _State state = _State.checking;
  int? bytes;
  int? seconds;
  String? restoredPath;
  String? error;
}

class _RestoreScreenState extends State<RestoreScreen> {
  final List<_Row> _rows = [];
  List<UploadTask> _owed = const [];
  bool _loading = true;
  bool _busy = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final services = SadaScope.of(context);
    try {
      final mine = await services.recordings.listMine();
      final owed = await UploadQueue().outstanding();
      if (!mounted) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(mine.map(_Row.new));
        _owed = owed;
        _loading = false;
      });
      // One at a time: each check is a real request to the storage.
      for (final row in _rows) {
        await _check(row);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notice = sadaErrorText(error, 'مش قادرين نقرا من السيرفر دلوقتي.');
      });
    }
  }

  Future<void> _check(_Row row) async {
    final services = SadaScope.of(context);
    try {
      final url = await services.recordings.playUrl(row.recording);
      final gone = await audioMissingAt(url);
      if (!mounted) return;
      setState(() => row.state = gone ? _State.missing : _State.present);
      if (!gone) await _measure(row, url);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        row.state = _State.failed;
        row.error = sadaErrorText(error, 'مش قادرين نسأل السيرفر.');
      });
    }
  }

  /// The size and the length of the file the server holds, read from its bytes.
  Future<void> _measure(_Row row, String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) return;
      if (!mounted) return;
      setState(() {
        row.bytes = response.bodyBytes.length;
        row.seconds = m4aDurationSeconds(response.bodyBytes) ?? row.recording.durationSeconds;
      });
    } catch (_) {
      // The status is already known; a size that cannot be read changes nothing.
    }
  }

  Future<void> _restore(_Row row) async {
    setState(() => _busy = true);
    final services = SadaScope.of(context);
    try {
      final url = await services.recordings.playUrl(row.recording);
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          row.state = _State.missing;
          _notice = 'السيرفر مارجّعش الملف — الحالة اتحدّثت.';
        });
        return;
      }
      final bytes = response.bodyBytes;
      final seconds = m4aDurationSeconds(bytes);
      String? path;
      if (!kIsWeb) {
        try {
          final dir = await getApplicationDocumentsDirectory();
          final folder = Directory('${dir.path}/restored');
          if (!await folder.exists()) await folder.create(recursive: true);
          final file = File('${folder.path}/${row.recording.id}.m4a');
          await file.writeAsBytes(bytes, flush: true);
          path = file.path;
        } catch (_) {
          path = null;
        }
      }
      if (!mounted) return;
      setState(() {
        row.bytes = bytes.length;
        row.seconds = seconds ?? row.seconds;
        row.restoredPath = path;
        _notice = path == null
            ? 'الملف اتقرا من السيرفر (${_size(bytes.length)}) — الحفظ على الجهاز مش متاح هنا.'
            : 'اتحفظ على الجهاز: ${_size(bytes.length)} · ${_clock(seconds ?? 0)}';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _notice = sadaErrorText(error, 'الاستعادة ماحصلتش.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(_Row row) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('مسح التسجيل؟'),
        content: const Text('الصف هيتشال من حسابك. الصوت مش موجود أصلًا على السيرفر.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('امسح')),
        ],
      ),
    );
    if (sure != true) return;
    setState(() => _busy = true);
    try {
      await SadaScope.of(context).recordings.delete(row.recording);
      if (!mounted) return;
      setState(() {
        _rows.remove(row);
        _notice = 'التسجيل اتمسح.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _notice = sadaErrorText(error, 'مش قادرين نمسح التسجيل.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _clock(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  static String _size(int bytes) {
    if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميجا';
    if (bytes >= 1024) return '${(bytes / 1024).round()} كيلو';
    return '$bytes بايت';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('استعادة من السيرفر')),
      body: PageBody(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Text('بنسأل السيرفر عن كل تسجيل ونجيب الملف نفسه، مش الصف بس.',
                  style: SadaText.style(size: 12.5, color: SadaColors.muted, height: 1.7)),
              const SizedBox(height: 12),
              if (_notice != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: SadaColors.accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(_notice!,
                      style: SadaText.style(size: 12.5, color: SadaColors.text, height: 1.6)),
                ),
              if (_owed.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: SadaColors.surfaceSoft,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: SadaColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('لسه ما اترفعوش من الجهاز', style: SadaText.display(size: 15)),
                      const SizedBox(height: 6),
                      for (final task in _owed)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('• ${task.title} — ${task.statusText}',
                              style: SadaText.style(size: 12, color: SadaColors.muted)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('مفيش تسجيلات على السيرفر.',
                      textAlign: TextAlign.center,
                      style: SadaText.style(size: 13, color: SadaColors.muted)),
                )
              else
                for (final row in _rows) _card(row),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(_Row row) {
    final (label, color) = switch (row.state) {
      _State.checking => ('بنسأل السيرفر…', SadaColors.muted),
      _State.present => ('الصوت موجود على السيرفر', SadaColors.accent),
      _State.missing => ('الصوت مش موجود على السيرفر', SadaColors.danger),
      _State.failed => ('مش قادرين نتأكد دلوقتي', SadaColors.muted),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: SadaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: SadaColors.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.recording.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SadaText.style(size: 14.5, weight: 600)),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                row.state == _State.present
                    ? Icons.cloud_done_rounded
                    : row.state == _State.missing
                        ? Icons.cloud_off_rounded
                        : Icons.cloud_queue_rounded,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(label, style: SadaText.style(size: 12, color: color))),
            ],
          ),
          if (row.state == _State.present && (row.bytes != null || row.seconds != null))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  if (row.seconds != null) _clock(row.seconds!),
                  if (row.bytes != null) _size(row.bytes!),
                ].join(' · '),
                style: SadaText.style(size: 11.5, color: SadaColors.muted),
              ),
            ),
          if (row.restoredPath != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('اتحفظ على الجهاز',
                  style: SadaText.style(size: 11.5, color: SadaColors.accent)),
            ),
          if (row.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(row.error!, style: SadaText.style(size: 11.5, color: SadaColors.muted)),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (row.state == _State.present)
                FilledButton.icon(
                  onPressed: _busy ? null : () => _restore(row),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('استعادة'),
                ),
              if (row.state == _State.present) const SizedBox(width: 8),
              if (row.state == _State.missing || row.state == _State.failed)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _delete(row),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('امسح'),
                ),
              const Spacer(),
              TextButton(
                onPressed: _busy ? null : () async {
                  setState(() => row.state = _State.checking);
                  await _check(row);
                },
                child: const Text('افحص تاني'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
