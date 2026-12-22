import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

const bool supportsLocalLibrary = true;
const bool supportsFileDownload = true;

Future<Uint8List> readFileBytes(String path) => File(path).readAsBytes();

Future<int> fileSize(String path) async {
  final file = File(path);
  if (!await file.exists()) return 0;
  return file.length();
}

Future<String> writeTempBytes(Uint8List bytes, String fileName) async {
  final dir = Directory.systemTemp.createTempSync('sada');
  final file = File('${dir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

/// Saves downloaded audio where the user can find it, and returns the path.
Future<String> saveDownload(Uint8List bytes, String fileName) async {
  Directory? directory;
  try {
    directory = await getDownloadsDirectory();
  } catch (_) {
    directory = null;
  }
  directory ??= await getApplicationDocumentsDirectory();
  final safeName = fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final file = File('${directory.path}${Platform.pathSeparator}$safeName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
