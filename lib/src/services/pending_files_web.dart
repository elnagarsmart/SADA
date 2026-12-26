import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> saveOriginal(String uid, String id, Uint8List bytes) async {
  final prefs = await SharedPreferences.getInstance();
  if (!await prefs.setString('sada.original.$uid.$id', base64Encode(bytes))) {
    throw StateError('تعذر حفظ النسخة المحلية.');
  }
}

Future<Uint8List> readOriginal(String uid, String id) async {
  final prefs = await SharedPreferences.getInstance();
  final encoded = prefs.getString('sada.original.$uid.$id');
  if (encoded == null) throw StateError('النسخة المحلية غير متاحة.');
  return base64Decode(encoded);
}
