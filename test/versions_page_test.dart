import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the current release card offers a download', () {
    final page = File('web_app/versions.html').readAsStringSync();
    final cards = RegExp(r'<article class="card[^>]*">.*?</article>', dotAll: true)
        .allMatches(page)
        .map((match) => match.group(0)!)
        .toList();
    expect(cards.length, greaterThan(1), reason: 'the page keeps older releases listed');
    // The current card is filled from release.json and is the only one allowed
    // to link the rolling files: /downloads holds the newest build, so an older
    // card handing it over would lie about what the download is.
    final current = cards.where((card) => card.contains('id="current-card"')).toList();
    expect(current.length, 1, reason: 'there is exactly one current card');
    expect(RegExp(r'href="downloads/').allMatches(current.single).length, 2,
        reason: 'the current card links the APK and the Windows setup');
    for (final older in cards.where((card) => card != current.single)) {
      expect(older.contains('downloads/'), isFalse,
          reason: 'an older card must not hand over the current file');
    }
  });
}
