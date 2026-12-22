import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SadaApp());
}

class SadaApp extends StatelessWidget {
  const SadaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SADA | صدى',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF080D1C),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B7CFF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SadaHomePage(),
    );
  }
}

class SadaHomePage extends StatefulWidget {
  const SadaHomePage({super.key});

  @override
  State<SadaHomePage> createState() => _SadaHomePageState();
}

class _SadaHomePageState extends State<SadaHomePage> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  Directory? _recordingsDirectory;
  List<File> _recordings = [];
  Timer? _timer;
  Duration _elapsed = Duration.zero;
  bool _isRecording = false;
  String? _playingPath;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prepare();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingPath = null);
    });
  }

  Future<void> _prepare() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}${Platform.pathSeparator}SADA Recordings');
      if (!await dir.exists()) await dir.create(recursive: true);
      _recordingsDirectory = dir;
      await _loadRecordings();
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تجهيز مساحة التسجيلات: $e');
    }
  }

  Future<void> _loadRecordings() async {
    final dir = _recordingsDirectory;
    if (dir == null) return;
    final items = <File>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File) {
        final name = entity.path.toLowerCase();
        if (['.m4a', '.aac', '.mp3', '.wav', '.ogg', '.opus', '.flac']
            .any(name.endsWith)) {
          items.add(entity);
        }
      }
    }
    items.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    if (mounted) setState(() => _recordings = items);
  }

  Future<void> _startRecording() async {
    try {
      if (_recordingsDirectory == null) await _prepare();
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        _showMessage('يرجى السماح باستخدام الميكروفون من إعدادات الجهاز.');
        return;
      }
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final path = '${_recordingsDirectory!.path}${Platform.pathSeparator}SADA_$stamp.m4a';
      await _player.stop();
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );
      _timer?.cancel();
      setState(() {
        _elapsed = Duration.zero;
        _isRecording = true;
        _playingPath = null;
        _error = null;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
      });
    } catch (e) {
      _showMessage('تعذر بدء التسجيل: $e');
    }
  }

  Future<void> _stopRecording() async {
    try {
      _timer?.cancel();
      await _recorder.stop();
      if (mounted) setState(() => _isRecording = false);
      await _loadRecordings();
    } catch (e) {
      _showMessage('تعذر إيقاف التسجيل: $e');
    }
  }

  Future<void> _importAudio() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      if (picked.path == null) {
        _showMessage('تعذر الوصول إلى الملف المحدد.');
        return;
      }
      if (_recordingsDirectory == null) await _prepare();
      final safeName = picked.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final target = File(
        '${_recordingsDirectory!.path}${Platform.pathSeparator}Imported_${DateTime.now().millisecondsSinceEpoch}_$safeName',
      );
      await File(picked.path!).copy(target.path);
      await _loadRecordings();
      _showMessage('تم استيراد التسجيل إلى SADA.');
    } catch (e) {
      _showMessage('تعذر استيراد الملف: $e');
    }
  }

  Future<void> _play(File file) async {
    try {
      if (_playingPath == file.path) {
        await _player.stop();
        setState(() => _playingPath = null);
        return;
      }
      await _player.stop();
      await _player.play(DeviceFileSource(file.path));
      setState(() => _playingPath = file.path);
    } catch (e) {
      _showMessage('تعذر تشغيل الملف: $e');
    }
  }

  Future<void> _delete(File file) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف التسجيل؟'),
        content: const Text('سيُحذف الملف من هذا الجهاز فقط.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await file.delete();
    if (_playingPath == file.path) {
      await _player.stop();
      _playingPath = null;
    }
    await _loadRecordings();
  }

  void _showMessage(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
    );
  }

  String _durationText(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  String _fileName(File file) => file.path.split(Platform.pathSeparator).last;

  String _fileSize(File file) {
    final bytes = file.lengthSync();
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF171C3A), Color(0xFF090D1B), Color(0xFF050811)],
            ),
          ),
          child: SafeArea(
            child: RefreshIndicator(
              onRefresh: _loadRecordings,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _header()),
                  SliverToBoxAdapter(child: _recordPanel()),
                  SliverToBoxAdapter(child: _sectionHeader()),
                  if (_error != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(_error!,
                            style: const TextStyle(color: Colors.orangeAccent)),
                      ),
                    ),
                  if (_recordings.isEmpty)
                    SliverToBoxAdapter(child: _emptyState())
                  else
                    SliverList.builder(
                      itemCount: _recordings.length,
                      itemBuilder: (context, index) =>
                          _recordingTile(_recordings[index]),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 36)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                colors: [Color(0xFF9C8BFF), Color(0xFF4BC8E8)],
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x554B8DFF), blurRadius: 22)
              ],
            ),
            child: const Icon(Icons.graphic_eq_rounded,
                color: Colors.white, size: 28),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SADA',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2)),
                Text('صدى • مساحة تسجيلاتك الصوتية',
                    style: TextStyle(color: Color(0xFFAEB5D0), fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'استيراد تسجيل',
            onPressed: _isRecording ? null : _importAudio,
            icon: const Icon(Icons.drive_folder_upload_outlined),
          ),
        ],
      ),
    );
  }

  Widget _recordPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xCC171D37),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0x334E78C9)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 12))
        ],
      ),
      child: Column(
        children: [
          Text(_isRecording ? 'جاري التسجيل' : 'جاهز لتسجيل جديد',
              style: const TextStyle(color: Color(0xFFBEC7E8), fontSize: 14)),
          const SizedBox(height: 12),
          Text(_durationText(_elapsed),
              style: const TextStyle(
                  fontSize: 42, fontWeight: FontWeight.w300, letterSpacing: 3)),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(23, (index) {
              final height = _isRecording
                  ? 9.0 + ((index * 17 + _elapsed.inSeconds * 11) % 30).toDouble()
                  : 8.0 + ((index * 13) % 16).toDouble();
              return Container(
                width: 4,
                height: height,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: _isRecording
                      ? const Color(0xFF61DDF2)
                      : const Color(0xFF7F80C9),
                  borderRadius: BorderRadius.circular(9),
                ),
              );
            }),
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: _isRecording ? _stopRecording : _startRecording,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: _isRecording
                      ? [const Color(0xFFFF6B83), const Color(0xFFD93E66)]
                      : [const Color(0xFF9E8BFF), const Color(0xFF4BBCEB)],
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0x664A9BEF), blurRadius: 24)
                ],
              ),
              child: Icon(
                _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                color: Colors.white,
                size: 36,
              ),
            ),
          ),
          const SizedBox(height: 13),
          Text(_isRecording ? 'اضغط للإيقاف والحفظ' : 'اضغط لبدء التسجيل',
              style: const TextStyle(color: Color(0xFFAEB5D0), fontSize: 12)),
        ],
      ),
    );
  }

  Widget _sectionHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
      child: Row(
        children: [
          const Expanded(
            child: Text('تسجيلاتي',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          ),
          Text('${_recordings.length} ملف',
              style: const TextStyle(color: Color(0xFF9CA7C8), fontSize: 12)),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 16),
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: const Color(0x66151B32),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0x223F5D9C)),
      ),
      child: const Column(
        children: [
          Icon(Icons.library_music_outlined,
              size: 42, color: Color(0xFF7885B9)),
          SizedBox(height: 12),
          Text('لا توجد تسجيلات بعد',
              style: TextStyle(fontWeight: FontWeight.w600)),
          SizedBox(height: 5),
          Text('ابدأ تسجيلًا جديدًا أو استورد ملفًا صوتيًا من جهازك.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9CA7C8), fontSize: 12)),
        ],
      ),
    );
  }

  Widget _recordingTile(File file) {
    final playing = _playingPath == file.path;
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 5, 18, 7),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xCC151B31),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x223F5D9C)),
      ),
      child: Row(
        children: [
          IconButton.filledTonal(
            onPressed: () => _play(file),
            icon: Icon(playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_fileName(file),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 4),
                Text(_fileSize(file),
                    style: const TextStyle(
                        color: Color(0xFF9CA7C8), fontSize: 11)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'حذف من الجهاز',
            onPressed: () => _delete(file),
            icon: const Icon(Icons.delete_outline_rounded,
                color: Color(0xFFB1B9D1)),
          ),
        ],
      ),
    );
  }
}
