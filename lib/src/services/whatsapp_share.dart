import '../config.dart';

/// The words a person sends on WhatsApp when they want someone to listen.
///
/// SADA has no public link to a recording: a share lives inside the app, for
/// the people the owner chose. So the message says what the recording is and
/// where to find it, and it never carries a link that would open the audio for
/// whoever happens to hold it.
class WhatsAppShare {
  const WhatsAppShare._();

  /// `1:05` for a minute and five seconds, `0:42` under a minute.
  static String duration(int seconds) {
    if (seconds <= 0) return '0:00';
    final minutes = seconds ~/ 60;
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  /// The message body, in the sender's own voice.
  static String message({
    required String title,
    required int durationSeconds,
    bool sharedWithThem = false,
    int segmentStartMs = 0,
    int? segmentEndMs,
  }) {
    final clean = title.trim().isEmpty ? 'تسجيل جديد' : title.trim();
    final segment = segmentLabel(segmentStartMs, segmentEndMs);
    // A shared recording is heard as the segment the owner saved, so the
    // length in the message is the segment's, not the whole file's.
    final length = segment == null
        ? duration(durationSeconds)
        : duration(((segmentEndMs ?? durationSeconds * 1000) - segmentStartMs) ~/ 1000);
    final lines = <String>['🎧 $clean — $length'];
    if (segment != null) {
      lines.add('هتسمع مقطع محدد: $segment');
    }
    if (sharedWithThem) {
      lines.add('شاركتها معاك على صدى، هتلاقيها في «وارد المشاركات».');
    } else {
      lines.add('افتح صدى على ${AppConfig.releaseBaseUrl.replaceFirst('https://', '')} '
          'وسجّل دخولك — ولو عايز أشاركها معاك، قولّي وأنا أبعتلك.');
    }
    return lines.join('\n');
  }

  /// `0:12 – 0:38` for a saved segment, or null when the whole recording is
  /// what gets shared.
  static String? segmentLabel(int startMs, int? endMs) {
    if (startMs <= 0 && endMs == null) return null;
    final from = duration((startMs / 1000).round());
    final to = endMs == null ? 'الآخر' : duration((endMs / 1000).round());
    return '$from – $to';
  }

  /// A wa.me link with the message already written. `https://wa.me/?text=…`
  /// opens the app with no recipient chosen, so the sender picks the person.
  static String link(String message) =>
      'https://wa.me/?text=${Uri.encodeComponent(message)}';
}
