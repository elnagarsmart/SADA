@Tags(['live'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sada/src/services/recordings_service.dart';
import 'package:sada/src/storage/audio_files.dart';
import 'package:sada/src/storage/audio_length.dart';
import 'package:sada/src/storage/b2_audio.dart';
import 'package:sada/src/storage/storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Runs against the real project: a recording is only saved when its audio can
/// be read back, and a row whose upload never landed is removed instead of
/// being left in the list with nothing behind it.
const _url = 'https://egdzitjhjtbloovqhxta.supabase.co';
const _anon =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVnZHppdGpoanRibG9vdnFoeHRhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc5MDMwNTAsImV4cCI6MjExMzQ3OTA1MH0._-58FCnmEj2h1U9eCqkOjR3_c0xjYBhIhPLOH1j2Loo';

/// Storage that pretends to upload and returns a path with nothing behind it:
/// the shape of the 1.0.40 failure, where the row was kept and the audio was
/// not there.
/// Answers the first PUT with a 403, the way an expired signed link does, and
/// lets the second one through to the real bucket.
class _ExpiredLinkOnce extends http.BaseClient {
  _ExpiredLinkOnce(this._inner);
  final http.Client _inner;
  int puts = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'PUT') {
      puts++;
      if (puts == 1) {
        return http.StreamedResponse(Stream.value(Uint8List(0)), 403);
      }
    }
    return _inner.send(request);
  }
}

/// A link as slow as a phone on a bad day: every request is held back so the
/// transfer takes real time, the way twelve megabytes do over mobile data.
class _SlowLink extends http.BaseClient {
  _SlowLink(this._inner, this.bytesPerSecond);
  final http.Client _inner;
  final int bytesPerSecond;
  int puts = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'PUT') puts++;
    final length = request.contentLength ?? 0;
    if (length > 0) {
      final seconds = length / bytesPerSecond;
      await Future<void>.delayed(Duration(milliseconds: (seconds * 1000).round()));
    }
    return _inner.send(request);
  }
}

class _UploadThatNeverLands implements AudioFiles {
  _UploadThatNeverLands(this._real);
  final AudioFiles _real;

  @override
  Future<String> upload({
    required String recordingId,
    required String path,
    required Uint8List bytes,
    required String filename,
    required String contentType,
  }) async =>
      path;

  @override
  Future<String> listenUrl(String recordingId, {String? path}) =>
      _real.listenUrl(recordingId, path: path);

  @override
  Future<String> downloadUrl(String recordingId, {String? path}) =>
      _real.downloadUrl(recordingId, path: path);

  @override
  Future<void> remove(String recordingId, {String? path}) =>
      _real.remove(recordingId, path: path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SupabaseClient client;
  late RecordingsService service;

  setUpAll(() async {
    // The test binding answers every socket with 400; this suite talks to the
    // real project on purpose.
    HttpOverrides.global = null;
    client = SupabaseClient(_url, _anon);
    final session = await client.auth.signInWithPassword(
      email: 'alnagarsmartsystem+chat@gmail.com',
      password: 'hqz9W2kMK98U',
    );
    expect(session.user, isNotNull);
    service = RecordingsService(client);
  });

  final bytes = File('test/fixtures/clip.m4a').readAsBytesSync();

  test('the length comes from the file itself', () {
    // The clip is four seconds of audio; nothing was counted while making it.
    expect(m4aDurationSeconds(bytes), 4);
    expect(m4aDurationSeconds(Uint8List(64)), isNull);
  });

  test('a real upload is saved with its own length and reads back', () async {
    final saved = await service.upload(
      bytes: bytes,
      title: 'اختبار حفظ الصوت',
      originalFilename: 'الاثنين ١٧.٢٠مغرب.m4a',
      mimeType: 'audio/mp4',
      durationSeconds: 4,
    );
    addTearDown(() async {
      await service.delete(saved);
    });
    expect(saved.fileSize, bytes.length);
    expect(saved.durationSeconds, 4);
    expect(saved.storagePath.endsWith('audio.m4a'), isTrue);

    final url = await service.playUrl(saved);
    final response = await http.get(Uri.parse(url));
    expect(response.statusCode, 200);
    expect(response.bodyBytes.length, bytes.length);
  });

  test('a rejected link is replaced and the file still lands', () async {
    final flaky = _ExpiredLinkOnce(http.Client());
    final audio = B2AudioFiles(client, httpClient: flaky);
    final guarded = RecordingsService(client, audio: (_) => audio);
    final saved = await guarded.upload(
      bytes: bytes,
      title: 'اختبار رابط منتهي',
      originalFilename: 'منتهي.m4a',
      mimeType: 'audio/mp4',
      durationSeconds: 4,
    );
    addTearDown(() async {
      await guarded.delete(saved);
    });
    expect(flaky.puts, 2, reason: 'the first link was rejected and a new one used');
    expect(saved.fileSize, bytes.length);
    final url = await guarded.playUrl(saved);
    final response = await http.get(Uri.parse(url));
    expect(response.statusCode, 200);
    expect(response.bodyBytes.length, bytes.length);
  });

  test('twelve megabytes over a slow link still lands', () async {
    final big = Uint8List(12 * 1024 * 1024);
    for (var i = 0; i < big.length; i += 4096) {
      big[i] = i % 251;
    }
    // 300 KB/s: twelve megabytes take about forty seconds, well past a phone's
    // patience and long enough that a stale link would have shown up.
    final slow = _SlowLink(http.Client(), 300 * 1024);
    final audio = B2AudioFiles(client, httpClient: slow);
    final guarded = RecordingsService(client, audio: (_) => audio);
    final watch = Stopwatch()..start();
    final saved = await guarded.upload(
      bytes: big,
      title: 'اختبار نت بطيء',
      originalFilename: 'بطيء.m4a',
      mimeType: 'audio/mp4',
      durationSeconds: 720,
    );
    addTearDown(() async {
      await guarded.delete(saved);
    });
    watch.stop();
    expect(saved.fileSize, big.length);
    final url = await guarded.playUrl(saved);
    final response = await http.get(Uri.parse(url));
    expect(response.statusCode, 200);
    expect(response.bodyBytes.length, big.length);
    // Twelve megabytes over five megabytes a part: three parts, not one link
    // that can expire halfway.
    expect(slow.puts, greaterThanOrEqualTo(3));
    expect(watch.elapsed.inSeconds, greaterThan(5));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('an upload that never lands leaves no row behind', () async {
    final sabotaged = RecordingsService(
      client,
      audio: (_) => _UploadThatNeverLands(Storage.audio(client)),
    );
    var id = '';
    await expectLater(
      sabotaged.upload(
        bytes: bytes,
        title: 'اختبار رفع فاشل',
        originalFilename: 'فشل.m4a',
        mimeType: 'audio/mp4',
        durationSeconds: 4,
      ),
      throwsA(isA<Exception>()),
    );
    // The row it created must be gone: nothing is left for the person to tap.
    final rows = await client
        .from('recordings')
        .select('id')
        .eq('title', 'اختبار رفع فاشل');
    expect(rows, isEmpty);
    expect(id, isEmpty);
  });
}
