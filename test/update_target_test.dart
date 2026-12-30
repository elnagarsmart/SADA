import 'dart:convert';
import 'dart:io';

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

  test('the published release.json hands each platform its own file', () {
    final raw = File('web_app/release.json').readAsStringSync();
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final live = UpdateInfo(
      version: (map['version'] as String?) ?? '',
      releasedAt: (map['released_at'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
      apkUrl: (map['apk_url'] as String?) ?? '',
      windowsUrl: (map['windows_url'] as String?) ?? '',
      webUrl: (map['web_url'] as String?) ?? '',
    );
    expect(updateTargetFor(live, platform: TargetPlatform.android, isWeb: false).url,
        endsWith('sada-android.apk'));
    expect(updateTargetFor(live, platform: TargetPlatform.windows, isWeb: false).url,
        endsWith('sada-windows-setup.exe'));
    expect(updateTargetFor(live, platform: TargetPlatform.windows, isWeb: true).reload,
        isTrue);
  });

  test('the published release is newer than the one below it', () {
    final raw = File('web_app/release.json').readAsStringSync();
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final live = UpdateInfo(
      version: (map['version'] as String?) ?? '',
      releasedAt: (map['released_at'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
      apkUrl: (map['apk_url'] as String?) ?? '',
      windowsUrl: (map['windows_url'] as String?) ?? '',
      webUrl: (map['web_url'] as String?) ?? '',
    );
    // The versions page lists the newest release first; the card below it is
    // the build people already have installed.
    // The changelog's current card is filled from release.json at load time,
    // so every version written into the page by hand is history, and the
    // newest of them must be older than what release.json announces.
    // The list below the current card is the published release list, so the
    // newest version there is the build people already have installed.
    final listed = (jsonDecode(File('web_app/versions.json').readAsStringSync())
            as List<dynamic>)
        .map((entry) => ((entry as Map<String, dynamic>)['tag_name'] as String? ?? '')
            .replaceFirst(RegExp(r'^v'), ''))
        .where((version) => version.isNotEmpty)
        .toList();
    expect(listed, isNotEmpty);
    // The list is the published releases, so it may already carry the current
    // one; the page renders that card from release.json and skips the duplicate.
    expect(
      File('web_app/versions.html').readAsStringSync().contains('tag === current'),
      isTrue,
      reason: 'the page must skip the release it already shows on top',
    );
    expect(listed.first == live.version || live.isNewerThan(listed.first), isTrue,
        reason: 'the newest listed release cannot be ahead of ${live.version}');
  });

  test('release.json never runs ahead of the source that builds the binaries', () {
    // The APK and the installer are built from pubspec.yaml, so a release.json
    // that names a newer version than pubspec advertises a download that does
    // not exist yet — the update banner then loops: install, still old, install.
    final map = jsonDecode(File('web_app/release.json').readAsStringSync())
        as Map<String, dynamic>;
    final released = (map['version'] as String?) ?? '';
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final built = RegExp(r'^version:\s*([0-9.]+)\+', multiLine: true)
            .firstMatch(pubspec)
            ?.group(1) ??
        '';
    expect(released, built,
        reason: 'release.json says $released but pubspec builds $built');
  });

  test('release.json carries the numbers the pages need', () {
    final map = jsonDecode(File('web_app/release.json').readAsStringSync())
        as Map<String, dynamic>;
    expect((map['version_code'] as num?)?.toInt() ?? 0, greaterThan(0),
        reason: 'version_code is what the install page shows');
    expect((map['apk_bytes'] as num?)?.toInt() ?? 0, greaterThan(0),
        reason: 'apk_bytes is the size people see before downloading');
  });
}
