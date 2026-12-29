import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/storage/upload_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  UploadTask task({String id = 't1', String path = '/tmp/does-not-exist.m4a'}) => UploadTask(
        id: id,
        path: path,
        title: 'تسجيل',
        originalFilename: 'a.m4a',
        mimeType: 'audio/mp4',
        durationSeconds: 12,
        createdAt: DateTime(2026, 12, 29, 6),
      );

  test('a task survives being saved and read back', () async {
    final queue = UploadQueue();
    await queue.add(task());
    final again = UploadQueue();
    final tasks = await again.load();
    expect(tasks, hasLength(1));
    expect(tasks.single.title, 'تسجيل');
    expect(tasks.single.state, UploadState.pending);
    expect(tasks.single.statusText, 'مستني الرفع');
  });

  test('a failure keeps the task, its attempt count and the server code', () async {
    final queue = UploadQueue();
    await queue.add(task());
    final after = await queue.run(task(), (t) async {
      throw StateError('StorageFailure(upload_failed, status: 403)');
    });
    expect(after.state, UploadState.failed);
    expect(after.attempts, 1);
    expect(after.errorCode, 'upload_failed');
    expect(after.statusText, contains('upload_failed'));
    expect(await queue.outstanding(), hasLength(1));
  });

  test('a blink is retried and the task ends uploaded', () async {
    final queue = UploadQueue();
    await queue.add(task());
    var calls = 0;
    final results = await queue.drain((t) async {
      calls++;
      if (calls < 3) throw StateError('StorageFailure(network)');
      return 'row-1';
    });
    expect(calls, 3);
    expect(results.single.state, UploadState.uploaded);
    expect(results.single.recordingId, 'row-1');
    expect(await queue.outstanding(), isEmpty);
  });

  test('a file is only deleted once the server has it', () async {
    final dir = await Directory.systemTemp.createTemp('sada_queue');
    final file = File('${dir.path}/clip.m4a')..writeAsBytesSync([1, 2, 3]);
    final queue = UploadQueue();
    await queue.add(task(path: file.path));
    await queue.discardLocalFileIfSettled(task(path: file.path));
    expect(file.existsSync(), isTrue);
    await queue.discardLocalFileIfSettled(task(path: file.path).copyWith(state: UploadState.uploaded));
    expect(file.existsSync(), isFalse);
  });

  test('the wait grows with each attempt', () {
    expect(UploadQueue.backoffFor(1), const Duration(seconds: 2));
    expect(UploadQueue.backoffFor(2), const Duration(seconds: 6));
    expect(UploadQueue.backoffFor(3), const Duration(seconds: 15));
    expect(UploadQueue.maxAttempts, 3);
  });
}
