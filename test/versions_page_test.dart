import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the newest release card offers a download', () {
    final page = File('web_app/versions.html').readAsStringSync();
    final cards = RegExp(r'<article class="card[^"]*">.*?</article>', dotAll: true)
        .allMatches(page)
        .map((match) => match.group(0)!)
        .toList();
    expect(cards.length, greaterThan(1), reason: 'the page keeps older releases listed');
    // /downloads holds one rolling file per platform, so only the card that
    // matches it may link it. Older cards are changelog only.
    expect(RegExp(r'href="downloads/').allMatches(cards.first).length, 2);
    for (final older in cards.skip(1)) {
      expect(older.contains('downloads/'), isFalse,
          reason: 'an older card must not hand over the current file');
    }
  });
}
