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
    final ticket = await _call({
      'action': 'upload',
      'recording_id': recordingId,
      'filename': filename,
      'content_type': contentType,
    });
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

    http.Response put;
    try {
      put = await _http.put(Uri.parse(url), headers: headers, body: bytes);
    } catch (_) {
      throw StorageFailure('network');
    }
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw StorageFailure('upload_failed', status: put.statusCode);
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
