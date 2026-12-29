import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// An audio file another app handed to SADA: the phone's recorder, a file
/// manager, WhatsApp. The path points at a copy inside the app's own cache, so
/// it keeps working after the sending screen is gone.
class IncomingAudio {
  const IncomingAudio({required this.path, required this.name});

  final String path;

  /// The name the other app gave it, used as the suggested recording name.
  final String name;

  /// "recording_2026-12-28.m4a" -> "recording 2026-12-28", without the folder
  /// or the extension, because the title is what a person reads in the list.
  String get suggestedTitle {
    final base = name.split('/').last;
    final dot = base.lastIndexOf('.');
    final withoutExtension = dot > 0 ? base.substring(0, dot) : base;
    return withoutExtension.replaceAll('_', ' ').trim();
  }
}

const MethodChannel _channel = MethodChannel('sada/share');

List<IncomingAudio> _parse(Object? raw) {
  if (raw is! List) return const [];
  final files = <IncomingAudio>[];
  for (final item in raw) {
    if (item is Map) {
      final path = item['path'] as String?;
      final name = item['name'] as String?;
      if (path == null || path.isEmpty) continue;
      files.add(IncomingAudio(path: path, name: name ?? path.split('/').last));
    }
  }
  return files;
}

/// Files that arrived while the app was not listening (a cold start from the
/// share sheet). The platform hands them over once.
Future<List<IncomingAudio>> takeIncomingAudio() async {
  // dart:io answers nothing in a browser, and asking it throws.
  if (kIsWeb || !Platform.isAndroid) return const [];
  try {
    return _parse(await _channel.invokeMethod<Object?>('pending'));
  } catch (_) {
    return const [];
  }
}

/// Files that arrive while the app is already open.
void listenForIncomingAudio(void Function(List<IncomingAudio> files) onFiles) {
  if (kIsWeb || !Platform.isAndroid) return;
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'received') {
      final files = _parse(call.arguments);
      if (files.isNotEmpty) onFiles(files);
    }
    return null;
  });
}
