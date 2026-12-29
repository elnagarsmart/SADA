import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'audio_files.dart';
import 'storage_failure.dart';

/// Recording files on Backblaze B2, reached through the `sada-upload-url`
/// function. The function holds the bucket credentials; the app only ever
/// receives short-lived presigned URLs, so no secret ships with the app.
class B2AudioFiles implements AudioFiles {
  B2AudioFiles(this._client, {http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final SupabaseClient _client;
  final http.Client _http;

  Uri get _endpoint => Uri.parse(AppConfig.uploadFunctionUrl);

  Map<String, String> _authHeaders() {
    final token = _client.auth.currentSession?.accessToken;
    if (token == null || token.isEmpty) {
      throw StorageFailure('unauthorized', status: 401);
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    http.Response response;
    try {
      response = await _http.post(_endpoint, headers: _authHeaders(), body: jsonEncode(body));
    } catch (_) {
      throw StorageFailure('network');
    }
    Map<String, dynamic> data = const {};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {
        // A non-JSON body from a proxy still means the call failed.
      }
    }
    if (response.statusCode >= 400) {
      final code = (data['error'] as String?)?.trim();
      throw StorageFailure(
        code == null || code.isEmpty ? 'request_failed' : code,
        status: response.statusCode,
      );
    }
    return data;
  }

  @override
  Future<String> upload({
    required String recordingId,
    required String path,
    required Uint8List bytes,
    required String filename,
    required String contentType,
  }) async {
    Map<String, dynamic> ticket = await _call({
      'action': 'upload',
      'recording_id': recordingId,
      'filename': filename,
      'content_type': contentType,
    });

    // A signed link lives fifteen minutes. A long recording on a slow uplink can
    // outlive it, and B2 answers that with a 403 that looks like a permissions
    // problem. A fresh link and one more try costs nothing; the queue above
    // retries the whole thing if this still fails.
    http.Response? put;
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      final url = (ticket['url'] as String?)?.trim();
      if (url == null || url.isEmpty) {
        throw StorageFailure('upload_url_missing');
      }
      final headers = <String, String>{};
      final raw = ticket['headers'];
      if (raw is Map) {
        raw.forEach((key, value) {
          if (key != null && value != null) headers['$key'] = '$value';
        });
      }
      if (!headers.keys.any((key) => key.toLowerCase() == 'content-type')) {
        headers['Content-Type'] = contentType;
      }
      try {
        put = await _http.put(Uri.parse(url), headers: headers, body: bytes);
        lastError = null;
      } catch (error) {
        put = null;
        lastError = error;
      }
      final status = put?.statusCode;
      final retryable = put == null || status == 400 || status == 403 || status == 408 || (status != null && status >= 500);
      if (!retryable) break;
      if (attempt == 1) break;
      // Ask for a new link before the second try.
      try {
        ticket = await _call({
          'action': 'upload',
          'recording_id': recordingId,
          'filename': filename,
          'content_type': contentType,
        });
      } catch (_) {
        break;
      }
    }

    if (put == null) {
      throw StorageFailure('network');
    }
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw StorageFailure('upload_failed', status: put.statusCode);
    }
    if (lastError != null) {
      throw StorageFailure('network');
    }

    final stored = (ticket['storage_path'] as String?)?.trim();
    return stored == null || stored.isEmpty ? path : stored;
  }

  @override
  Future<String> listenUrl(String recordingId, {String? path}) =>
      _urlFor('listen', recordingId);

  @override
  Future<String> downloadUrl(String recordingId, {String? path}) =>
      _urlFor('download', recordingId);

  Future<String> _urlFor(String action, String recordingId) async {
    final data = await _call({'action': action, 'recording_id': recordingId});
    final url = (data['url'] as String?)?.trim();
    if (url == null || url.isEmpty) {
      throw StorageFailure('url_missing');
    }
    return url;
  }

  @override
  Future<void> remove(String recordingId, {String? path}) async {
    // The function has no delete action. Deleting the recording row removes
    // every grant, so the file stops being reachable; the object itself is
    // cleaned up on the storage side.
  }
}
