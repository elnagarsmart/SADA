import 'dart:typed_data';

import 'package:http/http.dart' as http;

const bool supportsLocalLibrary = false;

Future<Uint8List> readFileBytes(String path) async {
  final response = await http.get(Uri.parse(path));
  if (response.statusCode >= 400) {
    throw StateError('تعذر قراءة الملف الصوتي (${response.statusCode})');
  }
  return response.bodyBytes;
}

Future<int> fileSize(String path) async {
  try {
    final bytes = await readFileBytes(path);
    return bytes.length;
  } catch (_) {
    return 0;
  }
}

Future<String> writeTempBytes(Uint8List bytes, String fileName) async {
  throw UnsupportedError('غير مدعوم على الويب');
}
