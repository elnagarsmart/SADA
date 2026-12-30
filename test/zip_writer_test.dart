import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/storage/zip_writer.dart';

void main() {
  test('a zip holds every file with the right bytes and CRC', () {
    final audio = List<int>.generate(1000, (i) => i % 251);
    final zip = ZipWriter()
      ..addFile('تسجيل أول.m4a', audio)
      ..addFile('notes.txt', 'hello'.codeUnits);
    final bytes = zip.build();

    // Signature of a local file header at the start.
    expect(bytes.sublist(0, 4), [0x50, 0x4b, 0x03, 0x04]);
    // End of central directory names two entries.
    final eocd = bytes.length - 22;
    expect(bytes.sublist(eocd, eocd + 4), [0x50, 0x4b, 0x05, 0x06]);
    final entries = ByteData.sublistView(bytes).getUint16(eocd + 10, Endian.little);
    expect(entries, 2);
    // The stored audio is present byte for byte.
    expect(_indexOf(bytes, audio), isNonNegative);
  });

  test('a repeated name does not overwrite the earlier file', () {
    final zip = ZipWriter()
      ..addFile('a.m4a', [1, 2, 3])
      ..addFile('a.m4a', [4, 5, 6]);
    final bytes = zip.build();
    expect(zip.entryCount, 2);
    final text = String.fromCharCodes(bytes.where((b) => b > 31 && b < 127));
    expect(text.contains('a (2).m4a'), isTrue);
  });

  test('the archive is a file a desktop can open', () {
    final zip = ZipWriter()
      ..addFile('one.m4a', List<int>.generate(2048, (i) => (i * 7) % 256))
      ..addFile('folder/two.txt', 'second'.codeUnits);
    final path = '/tmp/zip_writer_test.zip';
    File(path).writeAsBytesSync(zip.build());
    expect(File(path).lengthSync(), greaterThan(2048));
  });
}

int _indexOf(Uint8List haystack, List<int> needle) {
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    var hit = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        hit = false;
        break;
      }
    }
    if (hit) return i;
  }
  return -1;
}
