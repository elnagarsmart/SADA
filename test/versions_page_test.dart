import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the current release card offers the newest download', () {
    final page = File('web_app/versions.html').readAsStringSync();
    // The current card is filled from release.json at load time and is the one
    // place the newest build is handed over.
    expect(RegExp(r'id="current-card"').allMatches(page).length, 1,
        reason: 'there is exactly one current card');
    expect(page.contains('id="cur-apk"') && page.contains('id="cur-win"'), isTrue,
        reason: 'the current card links the APK and the Windows setup');
    expect(page.contains("fetch('release.json'"), isTrue,
        reason: 'the current card cannot announce a version the app does not serve');
    // No card hands over a rolling file: every older card links its own release
    // assets from the published list, so a card can never lie about what the
    // download is.
    expect(page.contains('href="downloads/'), isFalse,
        reason: 'a card must not link a rolling download path');
    expect(page.contains("fetch('versions.json'"), isTrue,
        reason: 'older cards come from the published release list');
  });
}
