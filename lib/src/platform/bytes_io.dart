import 'dart:io';
import 'dart:typed_data';

const bool supportsLocalLibrary = true;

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
