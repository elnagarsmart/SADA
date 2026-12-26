import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

/// One place for the audio profile, so the bitrate is easy to change.
///
/// A minute at 24 kbps is about 180 KB, an hour about 11 MB.
class AudioSettings {
  const AudioSettings._();

  /// Bits per second used for new recordings. Keep this low on purpose:
  /// speech stays clear and the file stays small.
  static const int recordingBitRate = 24000;

  /// Mono: voice recordings do not need a second channel.
  static const int recordingChannels = 1;

  static const int recordingSampleRate = 48000;

  /// Opus is the best size/quality here and works on the web and desktop;
  /// Android and iOS record AAC-LC, which every one of them plays natively.
  static AudioEncoder get encoder {
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux)) {
      return AudioEncoder.wav;
    }
    if (kIsWeb) {
      return AudioEncoder.opus;
    }
    return AudioEncoder.aacLc;
  }

  static String get fileExtension => encoder == AudioEncoder.wav
      ? 'wav' : encoder == AudioEncoder.opus ? 'opus' : 'm4a';

  static String get mimeType => encoder == AudioEncoder.wav
      ? 'audio/wav' : encoder == AudioEncoder.opus ? 'audio/ogg' : 'audio/mp4';

  static RecordConfig get recordConfig => RecordConfig(
        encoder: encoder,
        bitRate: recordingBitRate,
        numChannels: recordingChannels,
        sampleRate: encoder == AudioEncoder.wav ? 16000 : recordingSampleRate,
      );
}
