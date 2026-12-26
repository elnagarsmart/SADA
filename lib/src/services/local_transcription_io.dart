import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:whisper_wrapper/whisper_wrapper.dart';

Future<String> transcribeLocally(Uint8List bytes, String filename) async {
  final temp = await getTemporaryDirectory();
  final directory = await temp.createTemp('sada-transcribe-');
  try {
    final ext = filename.contains('.') ? filename.split('.').last.toLowerCase() : 'wav';
    final safeExt = RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext) ? ext : 'wav';
    var audio = File('${directory.path}/audio.$safeExt');
    await audio.writeAsBytes(bytes, flush: true);
    if (Platform.isWindows && safeExt != 'wav') {
      final output = '${directory.path}/converted.wav';
      try {
        final result = await Process.run('ffmpeg', ['-i', audio.path, '-ar', '16000', '-ac', '1', output]);
        if (result.exitCode != 0) throw StateError('تعذر تحويل الصوت.');
      } on ProcessException {
        throw StateError('ثبّت FFmpeg لتحويل الملفات المضغوطة على Windows، أو استخدم WAV.');
      }
      audio = File(output);
    }
    final result = await WhisperController().transcribe(
      model: WhisperModel.base, audioPath: audio.path, lang: 'auto',
    );
    return result?.transcription.text.trim() ?? '';
  } finally {
    try { await directory.delete(recursive: true); } catch (_) {}
  }
}
