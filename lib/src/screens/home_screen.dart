import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../app.dart';
import '../audio_settings.dart';
import '../models.dart';
import '../storage/storage_failure.dart';
import '../platform/bytes.dart';
import '../theme.dart';
import 'friends_screen.dart';
import 'profile_screen.dart';
import 'recording_detail_screen.dart';
import 'shared_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.profile});

  final Profile profile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AudioRecorder _recorder = AudioRecorder();
  late Profile _profile = widget.profile;
  final List<Recording> _mine = [];
  final List<Recording> _incoming = [];
  Timer? _timer;
  Duration _elapsed = Duration.zero;
  bool _isRecording = false;
  bool _busy = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final services = SadaScope.of(context);
      final mine = await services.recordings.listMine();
      final incoming = await services.recordings.listSharedWithMe();
      final profile = await services.profiles.mine();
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
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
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
        _showMessage('يرجى السماح باستخدام الميكروفون من إعدادات الجهاز.');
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
        _elapsed = Duration.zero;
        _error = null;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
      });
    } catch (error) {
      _showMessage('تعذر بدء التسجيل: $error');
    }
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    setState(() => _isRecording = false);
    try {
      final path = await _recorder.stop();
      if (path == null || path.isEmpty) {
        _showMessage('مفيش تسجيل اتحفظ.');
        return;
      }
      await _upload(path, duration: _elapsed.inMilliseconds / 1000);
    } catch (error) {
      _showMessage('تعذر إيقاف التسجيل: $error');
    }
  }

  Future<void> _upload(String path, {required double duration}) async {
    setState(() => _busy = true);
    try {
      final bytes = await readFileBytes(path);
      if (bytes.isEmpty) {
        _showMessage('الملف فاضي، جرب تسجل تاني.');
        return;
      }
      final mime = AudioSettings.mimeType;
      final extension = AudioSettings.fileExtension;
      final services = SadaScope.of(context);
      await services.recordings.upload(
        bytes: bytes,
        title: 'تسجيل ${_stamp()}',
        originalFilename: 'sada_${DateTime.now().millisecondsSinceEpoch}.$extension',
        mimeType: mime,
        durationSeconds: duration.round(),
      );
      _showMessage('تم حفظ التسجيل في حسابك.');
      await _refresh();
    } catch (error) {
      _showMessage(_readable(error, 'تعذر رفع التسجيل'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
        withData: kIsWeb,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        bytes = await readFileBytes(picked.path!);
      }
      if (bytes == null) {
        _showMessage('تعذر الوصول إلى الملف المحدد.');
        return;
      }
      final name = picked.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      setState(() => _busy = true);
      final services = SadaScope.of(context);
      await services.recordings.upload(
        bytes: bytes,
        title: name.isEmpty ? 'ملف صوتي' : name,
        originalFilename: picked.name,
        mimeType: picked.extension == null ? 'audio/mpeg' : 'audio/${picked.extension}',
      );
      _showMessage('تم استيراد الملف إلى حسابك.');
      await _refresh();
    } catch (error) {
      _showMessage(_readable(error, 'تعذر استيراد الملف'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _readable(Object error, String fallback) =>
      error is StorageFailure ? error.message : '$fallback: $error';

  String _stamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(now.day)}/${two(now.month)} ${two(now.hour)}:${two(now.minute)}';
  }

  void _showMessage(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _open(Recording recording) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecordingDetailScreen(recording: recording)),
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: SadaTheme.gradient,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                _header(),
                _recordPanel(),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Text(_error!, style: const TextStyle(color: SadaColors.danger)),
                  ),
                if (_incoming.isNotEmpty) _incomingSection(),
                _mineSection(),
              ],
            ),
          ),
        ),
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
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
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
                Text(_profile.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                if ((_profile.username ?? '').isNotEmpty)
                  Text('@${_profile.username}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(color: SadaColors.muted, fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'الأصدقاء',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FriendsScreen()),
            ),
            icon: const Icon(Icons.people_alt_outlined),
          ),
          IconButton(
            tooltip: 'ملفي',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
            icon: const Icon(Icons.person_outline_rounded),
          ),
        ],
      ),
    );
  }

  Widget _avatar() {
    final path = _profile.avatarPath;
    if (path != null && path.isNotEmpty) {
      final services = SadaScope.of(context);
      return FutureBuilder<String>(
        future: services.profiles.avatarUrl(path),
        builder: (context, snapshot) {
          final url = snapshot.data;
          if (url == null) {
            return const CircleAvatar(radius: 22, backgroundColor: Color(0x33171D37));
          }
          return CircleAvatar(radius: 22, backgroundImage: NetworkImage(url));
        },
      );
    }
    return CircleAvatar(
      radius: 22,
      backgroundColor: const Color(0x33171D37),
      child: Text(
        _profile.label.substring(0, 1),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _recordPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: SadaColors.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: SadaColors.border),
      ),
      child: Column(
        children: [
          Text(_isRecording ? 'جاري التسجيل' : 'جاهز لتسجيل جديد',
              style: const TextStyle(color: SadaColors.muted, fontSize: 13)),
          const SizedBox(height: 8),
          Text(_durationText(_elapsed),
              style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w300, letterSpacing: 3)),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(21, (index) {
              final height = _isRecording
                  ? 8.0 + ((index * 17 + _elapsed.inSeconds * 11) % 26).toDouble()
                  : 6.0 + ((index * 13) % 12).toDouble();
              return Container(
                width: 4,
                height: height,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: _isRecording ? SadaColors.accent : const Color(0xFF7F80C9),
                  borderRadius: BorderRadius.circular(9),
                ),
              );
            }),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: 'استيراد ملف صوتي',
                onPressed: _busy || _isRecording ? null : _import,
                icon: const Icon(Icons.drive_folder_upload_outlined),
              ),
              const SizedBox(width: 18),
              GestureDetector(
                onTap: _busy ? null : _toggleRecording,
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: _isRecording
                        ? [SadaColors.danger, const Color(0xFFD93E66)]
                        : [SadaColors.primary, SadaColors.accent]),
                    boxShadow: const [BoxShadow(color: Color(0x664A9BEF), blurRadius: 22)],
                  ),
                  child: Icon(_isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white, size: 34),
                ),
              ),
              const SizedBox(width: 18),
              IconButton.filledTonal(
                tooltip: 'تحديث',
                onPressed: _busy ? null : _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(minHeight: 2),
          ],
        ],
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
              const Expanded(
                child: Text('وصلت لك',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SharedScreen()),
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

  Widget _mineSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text('تسجيلاتي',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              Text('${_mine.length} ملف',
                  style: const TextStyle(color: SadaColors.muted, fontSize: 12)),
            ],
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_mine.isEmpty)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0x66151B32),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0x223F5D9C)),
            ),
            child: const Column(
              children: [
                Icon(Icons.library_music_outlined, size: 38, color: Color(0xFF7885B9)),
                SizedBox(height: 10),
                Text('لا توجد تسجيلات بعد',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('ابدأ تسجيلًا جديدًا أو استورد ملفًا صوتيًا من جهازك.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: SadaColors.muted, fontSize: 12)),
              ],
            ),
          )
        else
          ..._mine.map((recording) => _tile(recording, incoming: false)),
      ],
    );
  }

  Widget _tile(Recording recording, {required bool incoming}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 4, 18, 6),
      decoration: BoxDecoration(
        color: SadaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x223F5D9C)),
      ),
      child: ListTile(
        onTap: () => _open(recording),
        leading: CircleAvatar(
          backgroundColor: const Color(0x33171D37),
          child: Icon(incoming ? Icons.download_rounded : Icons.play_arrow_rounded),
        ),
        title: Text(recording.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [recording.durationText, recording.sizeText]
              .where((value) => value.isNotEmpty)
              .join(' • '),
          style: const TextStyle(fontSize: 11, color: SadaColors.muted),
        ),
        trailing: const Icon(Icons.chevron_left_rounded),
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
