import 'dart:html' as html;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

const bool supportsLocalLibrary = false;
const bool supportsFileDownload = true;

Future<Uint8List> readFileBytes(String path) async {
  final response = await http.get(Uri.parse(path));
  if (response.statusCode >= 400) {
    throw StateError('مش قادرين نقرا الملف الصوتي (${response.statusCode})');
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

/// Hands the file to the browser as a download. On the web there is no folder
/// to write to: the bytes become a blob the browser saves where it saves.
Future<String> saveDownload(Uint8List bytes, String fileName) async {
  final blob = html.Blob([bytes], 'application/octet-stream');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..download = fileName
    ..style.display = 'none';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  // Give the browser a moment to start the download before the URL dies.
  await Future<void>.delayed(const Duration(seconds: 1));
  html.Url.revokeObjectUrl(url);
  return fileName;
}
