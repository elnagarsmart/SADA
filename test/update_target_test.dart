import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/services/update_service.dart';

const info = UpdateInfo(
  version: '1.0.2',
  releasedAt: '2026-12-24',
  notes: '',
  apkUrl: 'https://example.test/sada-android.apk',
  windowsUrl: 'https://example.test/sada-windows-setup.exe',
  webUrl: 'https://example.test/',
);

void main() {
  test('android gets the APK', () {
    final target = updateTargetFor(info, platform: TargetPlatform.android, isWeb: false);
    expect(target.url, info.apkUrl);
    expect(target.reload, isFalse);
  });

  test('windows gets the installer and never the APK', () {
    final target = updateTargetFor(info, platform: TargetPlatform.windows, isWeb: false);
    expect(target.url, info.windowsUrl);
    expect(target.url.endsWith('.exe'), isTrue);
    expect(target.reload, isFalse);
  });

  test('web reloads itself instead of offering a file', () {
    final target = updateTargetFor(info, platform: TargetPlatform.windows, isWeb: true);
    expect(target.reload, isTrue);
    expect(target.url, info.webUrl);
    expect(target.label, 'إعادة التحميل');
  });

  test('a release without a windows link falls back to the download page', () {
    const bare = UpdateInfo(
      version: '1.0.3',
      releasedAt: '',
      notes: '',
      apkUrl: 'https://example.test/a.apk',
      windowsUrl: '',
      webUrl: 'https://example.test/',
    );
    final target = updateTargetFor(bare, platform: TargetPlatform.windows, isWeb: false);
    expect(target.url, bare.webUrl);
  });
}
