import 'dart:typed_data';

/// The length of an m4a/mp4 file, read from the file's own header.
///
/// The screen used to count seconds while it was recording, so an imported file
/// or a recording that was paused came out as 00:00 even when the audio was
/// fine. The `mvhd` box carries the real length and every m4a has one, so the
/// number comes from the file instead of from a stopwatch.
int? m4aDurationSeconds(Uint8List bytes) {
  final at = _findMvhd(bytes);
  if (at == null) return null;
  final p = at + 4; // version(1) + flags(3) start here
  if (p + 4 > bytes.length) return null;
  final version = bytes[p];
  int timescale;
  int duration;
  // version(1)+flags(3), then creation, modification, timescale, duration.
  if (version == 1) {
    if (p + 32 > bytes.length) return null;
    timescale = _u32(bytes, p + 20);
    duration = _u64(bytes, p + 24);
  } else if (version == 0) {
    if (p + 20 > bytes.length) return null;
    timescale = _u32(bytes, p + 12);
    duration = _u32(bytes, p + 16);
  } else {
    return null;
  }
  if (timescale <= 0 || duration <= 0) return null;
  final seconds = duration / timescale;
  if (seconds <= 0 || seconds > 24 * 60 * 60) return null;
  return seconds.round();
}

int? _findMvhd(Uint8List bytes) {
  for (var i = 4; i + 8 <= bytes.length; i++) {
    if (bytes[i] == 0x6D && // m
        bytes[i + 1] == 0x76 && // v
        bytes[i + 2] == 0x68 && // h
        bytes[i + 3] == 0x64) {
      return i;
    }
  }
  return null;
}

int _u32(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

int _u64(Uint8List b, int o) => (_u32(b, o) << 32) | _u32(b, o + 4);
