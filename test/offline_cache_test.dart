import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/models.dart';

void main() {
  test('a cached recording comes back with the same fields', () {
    final original = Recording(
      id: 'r1',
      ownerId: 'u1',
      title: 'نغمة اختبار',
      storagePath: 'u1/r1/file.m4a',
      durationSeconds: 40,
      coverPath: 'u1/recordings/r1/cover.jpg',
      createdAt: DateTime.utc(2026, 12, 24, 6, 30),
      shareId: 's1',
      shareStatus: 'active',
      canListen: true,
      canDownload: true,
      canReshare: false,
      canViewTranscript: true,
    );

    final stored = jsonDecode(jsonEncode(original.toMap())) as Map<String, dynamic>;
    final restored = Recording.fromCache(stored);

    expect(restored.id, original.id);
    expect(restored.ownerId, original.ownerId);
    expect(restored.title, original.title);
    expect(restored.storagePath, original.storagePath);
    expect(restored.durationSeconds, 40);
    expect(restored.coverPath, original.coverPath);
    expect(restored.createdAt, original.createdAt);
    // A saved copy must not quietly widen what the person may do.
    expect(restored.isMine, isFalse);
    expect(restored.shareStatus, 'active');
    expect(restored.canDownload, isTrue);
    expect(restored.canReshare, isFalse);
    expect(restored.canViewTranscript, isTrue);
  });

  test('his own recording stays his own after a cache round trip', () {
    const original = Recording(
      id: 'r2',
      ownerId: 'u1',
      title: 'خاص بي',
      storagePath: 'u1/r2/file.m4a',
    );
    final restored = Recording.fromCache(
      jsonDecode(jsonEncode(original.toMap())) as Map<String, dynamic>,
    );
    expect(restored.isMine, isTrue);
    expect(restored.shareId, isNull);
  });
}
