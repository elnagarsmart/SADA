import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

Future<File> _file(String uid, String id) async {
  if (!RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(uid) || !RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(id)) {
    throw const FormatException('Invalid recording identifier');
  }
  final root = await getApplicationSupportDirectory();
  final directory = Directory('${root.path}/sada-originals/$uid');
  await directory.create(recursive: true);
  return File('${directory.path}/$id');
}

Future<void> saveOriginal(String uid, String id, Uint8List bytes) async {
  await (await _file(uid, id)).writeAsBytes(bytes, flush: true);
}

Future<Uint8List> readOriginal(String uid, String id) async => (await _file(uid, id)).readAsBytes();
