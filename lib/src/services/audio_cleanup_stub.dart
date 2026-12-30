import 'dart:typed_data';

/// Audio cleanup runs in the browser's own audio engine, so the phone and the
/// desktop apps do not offer it: they would need a package and a native pass.
const bool supportsAudioCleanup = false;

Future<Uint8List> cleanAudio(Uint8List input) async {
  throw UnsupportedError('تنظيف الصوت متاح في المتصفح بس دلوقتي.');
}
