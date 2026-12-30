import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/services/whatsapp_share.dart';

void main() {
  test('a whole recording says its own length', () {
    final message = WhatsAppShare.message(title: 'درس', durationSeconds: 125);
    expect(message.contains('درس — 2:05'), isTrue);
    expect(message.contains('مقطع'), isFalse);
  });

  test('a saved segment is named, and its length is the segment', () {
    final message = WhatsAppShare.message(
      title: 'درس',
      durationSeconds: 600,
      segmentStartMs: 12000,
      segmentEndMs: 38000,
    );
    expect(message.contains('0:26'), isTrue, reason: 'the segment is 26 seconds long');
    expect(message.contains('هتسمع مقطع محدد: 0:12 – 0:38'), isTrue);
  });

  test('an open-ended segment runs to the end', () {
    expect(WhatsAppShare.segmentLabel(30000, null), '0:30 – الآخر');
    expect(WhatsAppShare.segmentLabel(0, null), isNull);
    expect(WhatsAppShare.segmentLabel(0, 5000), '0:00 – 0:05');
  });

  test('the link opens WhatsApp with the message written and no recipient', () {
    final link = WhatsAppShare.link(WhatsAppShare.message(title: 'أ', durationSeconds: 5));
    expect(link.startsWith('https://wa.me/?text='), isTrue);
    expect(link.contains('%D8%A3'), isTrue, reason: 'the Arabic title is encoded');
  });
}
