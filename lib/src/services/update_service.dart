import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';

/// What the app compares its own version against.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.releasedAt,
    required this.notes,
    required this.apkUrl,
    required this.webUrl,
  });

  final String version;
  final String releasedAt;
  final String notes;
  final String apkUrl;
  final String webUrl;

  /// True when [version] is newer than [current], comparing each dotted part as
  /// a number so 1.0.10 counts as newer than 1.0.9.
  bool isNewerThan(String current) {
    final a = _parts(version);
    final b = _parts(current);
    for (var i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
      final left = i < a.length ? a[i] : 0;
      final right = i < b.length ? b[i] : 0;
      if (left != right) return left > right;
    }
    return false;
  }

  static List<int> _parts(String value) => value
      .split('+')
      .first
      .split('.')
      .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();
}

/// Reads the small version file the app publishes next to itself.
class UpdateService {
  static Uri get _versionUri => Uri.parse('${AppConfig.releaseBaseUrl}/release.json');

  /// The newest published version, or null when the file is missing or the
  /// network is down. A failed check is never an error the person has to see.
  static Future<UpdateInfo?> latest() async {
    try {
      final response =
          await http.get(_versionUri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final map = jsonDecode(utf8.decode(response.bodyBytes));
      if (map is! Map<String, dynamic>) return null;
      final version = (map['version'] as String?)?.trim();
      if (version == null || version.isEmpty) return null;
      return UpdateInfo(
        version: version,
        releasedAt: (map['released_at'] as String?) ?? '',
        notes: (map['notes'] as String?) ?? '',
        apkUrl: (map['apk_url'] as String?) ?? '',
        webUrl: (map['web_url'] as String?) ?? AppConfig.releaseBaseUrl,
      );
    } catch (error) {
      debugPrint('update check skipped: $error');
      return null;
    }
  }

  /// The update worth showing, if the published version is newer than this build.
  static Future<UpdateInfo?> available() async {
    final latest = await UpdateService.latest();
    if (latest == null) return null;
    return latest.isNewerThan(AppConfig.appVersion) ? latest : null;
  }
}
