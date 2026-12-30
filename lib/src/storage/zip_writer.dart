import 'dart:typed_data';

/// A ZIP with no compression, built in memory.
///
/// «تنزيل الكل» hands over one file instead of one download per recording, and
/// the audio is already compressed, so storing the bytes as they are keeps the
/// whole thing small, fast and dependency-free. The result opens in Windows
/// Explorer, Android, macOS and any unzip tool.
class ZipWriter {
  final List<int> _bytes = <int>[];
  final List<_Entry> _entries = <_Entry>[];
  final DateTime _stamp;

  ZipWriter({DateTime? stamp}) : _stamp = stamp ?? DateTime(2026, 1, 1);

  int get entryCount => _entries.length;
  int get length => _bytes.length;

  /// Adds [data] under [name]. Names are kept as given; duplicate names are
  /// made unique so no file is silently lost.
  void addFile(String name, List<int> data) {
    final unique = _uniqueName(name);
    final offset = _bytes.length;
    final crc = _crc32(data);
    final nameBytes = _utf8(unique);

    _writeInt(0x04034b50); // local file header
    _writeShort(20); // version needed
    _writeShort(0x0800); // UTF-8 names
    _writeShort(0); // stored
    _writeShort(_dosTime(_stamp));
    _writeShort(_dosDate(_stamp));
    _writeInt(crc);
    _writeInt(data.length);
    _writeInt(data.length);
    _writeShort(nameBytes.length);
    _writeShort(0); // extra
    _bytes.addAll(nameBytes);
    _bytes.addAll(data);

    _entries.add(_Entry(
      name: nameBytes,
      crc: crc,
      size: data.length,
      offset: offset,
      time: _dosTime(_stamp),
      date: _dosDate(_stamp),
    ));
  }

  /// The finished archive.
  Uint8List build() {
    final directoryStart = _bytes.length;
    for (final entry in _entries) {
      _writeInt(0x02014b50); // central directory header
      _writeShort(20); // version made by
      _writeShort(20); // version needed
      _writeShort(0x0800);
      _writeShort(0);
      _writeShort(entry.time);
      _writeShort(entry.date);
      _writeInt(entry.crc);
      _writeInt(entry.size);
      _writeInt(entry.size);
      _writeShort(entry.name.length);
      _writeShort(0); // extra
      _writeShort(0); // comment
      _writeShort(0); // disk
      _writeShort(0); // internal attributes
      _writeInt(0); // external attributes
      _writeInt(entry.offset);
      _bytes.addAll(entry.name);
    }
    final directorySize = _bytes.length - directoryStart;

    _writeInt(0x06054b50); // end of central directory
    _writeShort(0);
    _writeShort(0);
    _writeShort(_entries.length);
    _writeShort(_entries.length);
    _writeInt(directorySize);
    _writeInt(directoryStart);
    _writeShort(0);

    return Uint8List.fromList(_bytes);
  }

  String _uniqueName(String name) {
    final taken = _entries.map((entry) => _decode(entry.name)).toSet();
    if (!taken.contains(name)) return name;
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final extension = dot > 0 ? name.substring(dot) : '';
    var index = 2;
    while (taken.contains('$base ($index)$extension')) {
      index++;
    }
    return '$base ($index)$extension';
  }

  void _writeInt(int value) {
    _bytes
      ..add(value & 0xff)
      ..add((value >> 8) & 0xff)
      ..add((value >> 16) & 0xff)
      ..add((value >> 24) & 0xff);
  }

  void _writeShort(int value) {
    _bytes
      ..add(value & 0xff)
      ..add((value >> 8) & 0xff);
  }

  static int _dosTime(DateTime t) => (t.hour << 11) | (t.minute << 5) | (t.second ~/ 2);

  static int _dosDate(DateTime t) => ((t.year - 1980) << 9) | (t.month << 5) | t.day;

  static List<int> _utf8(String text) => List<int>.from(text.codeUnits.isEmpty ? const [] : _encode(text));

  static List<int> _encode(String text) {
    final out = <int>[];
    for (final rune in text.runes) {
      if (rune < 0x80) {
        out.add(rune);
      } else if (rune < 0x800) {
        out..add(0xc0 | (rune >> 6))..add(0x80 | (rune & 0x3f));
      } else if (rune < 0x10000) {
        out
          ..add(0xe0 | (rune >> 12))
          ..add(0x80 | ((rune >> 6) & 0x3f))
          ..add(0x80 | (rune & 0x3f));
      } else {
        out
          ..add(0xf0 | (rune >> 18))
          ..add(0x80 | ((rune >> 12) & 0x3f))
          ..add(0x80 | ((rune >> 6) & 0x3f))
          ..add(0x80 | (rune & 0x3f));
      }
    }
    return out;
  }

  static String _decode(List<int> bytes) => String.fromCharCodes(bytes);

  static int _crc32(List<int> data) {
    var crc = 0xffffffff;
    for (final byte in data) {
      crc ^= byte;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
      }
    }
    return (crc ^ 0xffffffff) & 0xffffffff;
  }
}

class _Entry {
  _Entry({
    required this.name,
    required this.crc,
    required this.size,
    required this.offset,
    required this.time,
    required this.date,
  });

  final List<int> name;
  final int crc;
  final int size;
  final int offset;
  final int time;
  final int date;
}
