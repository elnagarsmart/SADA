import 'package:flutter_test/flutter_test.dart';
import 'package:sada/main.dart';
import 'package:sada/src/models.dart';

void main() {
  testWidgets('asks for configuration when Supabase is not configured', (tester) async {
    await tester.pumpWidget(const SadaApp(configured: false));
    await tester.pump();
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });

  test('a recording without a share belongs to its owner', () {
    final recording = Recording.fromMap({
      'id': 'r1',
      'owner_id': 'u1',
      'title': 'تسجيل',
      'storage_path': 'u1/r1/file.m4a',
      'original_filename': 'file.m4a',
      'mime_type': 'audio/mp4',
      'file_size': 2048,
      'duration_seconds': 75,
      'created_at': '2026-12-22T08:00:00Z',
    });
    expect(recording.isMine, isTrue);
    expect(recording.canDownload, isFalse);
    expect(recording.durationText, '01:15');
  });

  test('a shared recording carries the permissions and status of its share', () {
    final recording = Recording.fromMap(
      {
        'id': 'r2',
        'owner_id': 'u2',
        'title': 'مشترك',
        'storage_path': 'u2/r2/file.m4a',
        'original_filename': 'file.m4a',
        'mime_type': 'audio/mp4',
        'file_size': 1024,
        'duration_seconds': 5,
      },
      share: {
        'id': 's1',
        'status': 'pending',
        'can_listen': true,
        'can_download': true,
        'can_reshare': false,
        'can_view_transcript': true,
      },
    );
    expect(recording.isMine, isFalse);
    expect(recording.isPendingShare, isTrue);
    expect(recording.canDownload, isTrue);
    expect(recording.canViewTranscript, isTrue);
    expect(recording.canReshare, isFalse);
  });

  test('a profile is complete only with a username', () {
    const empty = Profile(id: 'u1');
    const named = Profile(id: 'u1', username: 'marwan');
    expect(empty.isComplete, isFalse);
    expect(named.isComplete, isTrue);
    expect(named.label, '@marwan');
  });

  test('transcript timestamps are shown as mm:ss', () {
    const segment = TranscriptSegment(id: 't1', startMs: 65000, text: 'نص');
    expect(segment.stamp, '01:05');
  });
}
